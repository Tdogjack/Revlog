import "server-only";
import { cache } from "react";
import { and, desc, eq, max, ne, sql } from "drizzle-orm";
import { z } from "zod";
import { db } from "@/db";
import { mileageReadings, reminders, serviceRecords, vehicles } from "@/db/schema";
import type { PlanItem } from "@/lib/service-plan";

// The database connection bypasses row-level security, so every query here
// must filter by the signed-in user's id.

const optionalText = z
  .string()
  .trim()
  .max(100)
  .transform((v) => v || null);

const wholeNumber = (label: string, min: number, max: number) =>
  z.preprocess(
    (v) => (typeof v === "string" ? v.replace(/[,\s]/g, "") : v),
    z.coerce
      .number({ message: `Enter a number for ${label}.` })
      .int(`Use a whole number for ${label}.`)
      .min(min, `${label[0].toUpperCase()}${label.slice(1)} looks too low.`)
      .max(max, `${label[0].toUpperCase()}${label.slice(1)} looks too high.`),
  );

export const vehicleInput = z.object({
  // Checked at submit time; reading the clock at module load breaks prerendering.
  year: wholeNumber("year", 1886, 9999).refine(
    (y) => y <= new Date().getFullYear() + 1,
    "Year looks too high.",
  ),
  make: z.string().trim().min(1, "Enter the make, like Honda.").max(50),
  model: z.string().trim().min(1, "Enter the model, like Civic.").max(50),
  trim: optionalText,
  nickname: optionalText,
  vin: z
    .string()
    .trim()
    .toUpperCase()
    .refine((v) => v === "" || /^[A-HJ-NPR-Z0-9]{17}$/.test(v), "A VIN is 17 letters and numbers.")
    .transform((v) => v || null),
  currentMileage: wholeNumber("mileage", 0, 2_000_000),
  builtOn: z
    .string()
    .trim()
    .refine(
      (v) => v === "" || /^\d{4}-(0[1-9]|1[0-2])-01$/.test(v),
      "Pick both the month and the 4-digit year it was built.",
    )
    .refine((v) => v === "" || v >= "1886-01-01", "Build year looks too low.")
    .refine(
      (v) => v === "" || v <= new Date().toISOString().slice(0, 10),
      "Build date can't be in the future.",
    )
    .transform((v) => v || null),
});

export type VehicleInput = z.infer<typeof vehicleInput>;

const VEHICLE_FIELDS = [
  "year",
  "make",
  "model",
  "trim",
  "nickname",
  "vin",
  "currentMileage",
  "builtMonth",
  "builtYear",
];

// The build date is picked as a month and year, and stored as the 1st of that month.
export function readVehicleFields(read: (key: string) => unknown) {
  const raw = Object.fromEntries(VEHICLE_FIELDS.map((k) => [k, String(read(k) ?? "")]));
  const month = raw.builtMonth.trim();
  const year = raw.builtYear.trim();
  raw.builtOn = month || year ? `${year}-${month}-01` : "";
  return raw;
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Ids come from the URL; anything that isn't a uuid would make Postgres error.
export const isUuid = (id: string) => uuidPattern.test(id);

// Memoized per request, like the other loaders the car pages share.
export const listVehicles = cache(async function listVehicles(userId: string) {
  return (
    db
      .select()
      .from(vehicles)
      .where(eq(vehicles.userId, userId))
      // Favorites first, then the user's order; cars added since sit at the top.
      .orderBy(
        desc(vehicles.favorite),
        sql`${vehicles.position} asc nulls first`,
        desc(vehicles.createdAt),
      )
  );
});

export async function setVehicleFavorite(userId: string, id: string, favorite: boolean) {
  if (!uuidPattern.test(id)) return;
  await db
    .update(vehicles)
    .set({ favorite })
    .where(and(eq(vehicles.id, id), eq(vehicles.userId, userId)));
}

// Swaps a car with its neighbor in the list as shown. Favorites and the rest
// are reordered separately, so a car never jumps across that line.
export async function moveVehicle(userId: string, id: string, direction: "up" | "down") {
  const cars = await listVehicles(userId);
  const index = cars.findIndex((c) => c.id === id);
  if (index === -1) return;
  const target = direction === "up" ? index - 1 : index + 1;
  const neighbor = cars[target];
  if (!neighbor || neighbor.favorite !== cars[index].favorite) return;

  const order = cars.map((c) => c.id);
  [order[index], order[target]] = [order[target], order[index]];
  await db.transaction(async (tx) => {
    for (const [position, carId] of order.entries()) {
      await tx
        .update(vehicles)
        .set({ position })
        .where(and(eq(vehicles.id, carId), eq(vehicles.userId, userId)));
    }
  });
}

// Puts the cars in the given order, as dragged. Favorites stay above the rest
// whatever order arrives, and cars left out keep their place after the others.
export async function setVehicleOrder(userId: string, ids: string[]) {
  const cars = await listVehicles(userId);
  const rank = (id: string) => {
    const i = ids.indexOf(id);
    return i === -1 ? ids.length + cars.findIndex((c) => c.id === id) : i;
  };
  const order = [...cars]
    .sort((a, b) => Number(b.favorite) - Number(a.favorite) || rank(a.id) - rank(b.id))
    .map((c) => c.id);
  await db.transaction(async (tx) => {
    for (const [position, carId] of order.entries()) {
      await tx
        .update(vehicles)
        .set({ position })
        .where(and(eq(vehicles.id, carId), eq(vehicles.userId, userId)));
    }
  });
}

export const getVehicle = cache(async function getVehicle(userId: string, id: string) {
  if (!uuidPattern.test(id)) return null;
  const [vehicle] = await db
    .select()
    .from(vehicles)
    .where(and(eq(vehicles.id, id), eq(vehicles.userId, userId)))
    .limit(1);
  return vehicle ?? null;
});

type Tx = Parameters<Parameters<typeof db.transaction>[0]>[0];

const utcToday = () => new Date().toISOString().slice(0, 10);

// Saves the odometer for the graph; a second reading on the same day replaces the first.
function recordReading(tx: Tx, userId: string, vehicleId: string, mileage: number, readOn: string) {
  return tx
    .insert(mileageReadings)
    .values({ userId, vehicleId, mileage, readOn })
    .onConflictDoUpdate({
      target: [mileageReadings.vehicleId, mileageReadings.readOn],
      set: { mileage },
    });
}

// Starter reminders stay "unknown" until the owner logs the service or says it's
// never been done, since assuming either would misreport a used car.
export async function createVehicle(userId: string, input: VehicleInput, plan: PlanItem[] = []) {
  return db.transaction(async (tx) => {
    const [vehicle] = await tx
      .insert(vehicles)
      .values({ ...input, userId })
      .returning({ id: vehicles.id });
    await recordReading(tx, userId, vehicle.id, input.currentMileage, utcToday());
    if (plan.length > 0) {
      const now = Date.now();
      await tx.insert(reminders).values(
        plan.map((item, i) => ({
          userId,
          vehicleId: vehicle.id,
          task: item.task,
          serviceCategory: item.service,
          intervalMiles: item.intervalMiles,
          intervalMonths: item.intervalMonths,
          lastDoneOn: null,
          lastDoneMileage: 0,
          startedOn: utcToday(),
          // Reminders list oldest first, so this keeps them in plan order.
          createdAt: new Date(now + i),
        })),
      );
    }
    return vehicle;
  });
}

export async function updateVehicle(userId: string, id: string, input: VehicleInput) {
  if (!uuidPattern.test(id)) return false;
  return db.transaction(async (tx) => {
    const [before] = await tx
      .select({ currentMileage: vehicles.currentMileage })
      .from(vehicles)
      .where(and(eq(vehicles.id, id), eq(vehicles.userId, userId)))
      .limit(1);
    if (!before) return false;
    await tx
      .update(vehicles)
      .set(input)
      .where(and(eq(vehicles.id, id), eq(vehicles.userId, userId)));
    if (before.currentMileage !== input.currentMileage) {
      await recordReading(tx, userId, id, input.currentMileage, utcToday());
    }
    return true;
  });
}

export const mileageInput = wholeNumber("mileage", 0, 2_000_000);

// The owner's local date when one was sent and looks right.
export const localDateOrToday = (value: unknown) =>
  typeof value === "string" && /^\d{4}-\d{2}-\d{2}$/.test(value) ? value : undefined;

// `readOn` is the owner's local date when the browser sends one.
export async function setVehicleMileage(
  userId: string,
  id: string,
  currentMileage: number,
  readOn = utcToday(),
) {
  await db.transaction(async (tx) => {
    const updated = await tx
      .update(vehicles)
      .set({ currentMileage })
      .where(and(eq(vehicles.id, id), eq(vehicles.userId, userId)))
      .returning({ id: vehicles.id });
    if (updated.length > 0) await recordReading(tx, userId, id, currentMileage, readOn);
  });
}

export function listMileageReadings(userId: string, vehicleId?: string) {
  return db
    .select({
      id: mileageReadings.id,
      vehicleId: mileageReadings.vehicleId,
      readOn: mileageReadings.readOn,
      mileage: mileageReadings.mileage,
    })
    .from(mileageReadings)
    .where(
      vehicleId
        ? and(eq(mileageReadings.userId, userId), eq(mileageReadings.vehicleId, vehicleId))
        : eq(mileageReadings.userId, userId),
    );
}

export const readingInput = z.object({
  readOn: z
    .string()
    .regex(/^\d{4}-\d{2}-\d{2}$/, "Pick the date of the reading.")
    .refine((d) => !Number.isNaN(Date.parse(d)), "Pick the date of the reading."),
  mileage: mileageInput,
});
export type ReadingInput = z.infer<typeof readingInput>;

export async function getMileageReading(userId: string, vehicleId: string, readingId: string) {
  if (!uuidPattern.test(readingId)) return null;
  const [reading] = await db
    .select({ id: mileageReadings.id, readOn: mileageReadings.readOn, mileage: mileageReadings.mileage })
    .from(mileageReadings)
    .where(
      and(
        eq(mileageReadings.id, readingId),
        eq(mileageReadings.vehicleId, vehicleId),
        eq(mileageReadings.userId, userId),
      ),
    )
    .limit(1);
  return reading ?? null;
}

export type ReadingChange = "saved" | "missing" | "taken";

// Corrects a reading's date or mileage. The car's odometer follows when this
// reading set it, or when the corrected number is higher.
export async function editMileageReading(
  userId: string,
  vehicleId: string,
  readingId: string,
  input: ReadingInput,
): Promise<ReadingChange> {
  if (!uuidPattern.test(readingId)) return "missing";
  return db.transaction(async (tx) => {
    const found = await readingWithCar(tx, userId, vehicleId, readingId);
    if (!found) return "missing";
    // One reading per day; another one already on that date would collide.
    const [clash] = await tx
      .select({ id: mileageReadings.id })
      .from(mileageReadings)
      .where(
        and(
          eq(mileageReadings.vehicleId, vehicleId),
          eq(mileageReadings.readOn, input.readOn),
          ne(mileageReadings.id, readingId),
        ),
      )
      .limit(1);
    if (clash) return "taken";
    await tx
      .update(mileageReadings)
      .set({ readOn: input.readOn, mileage: input.mileage, updatedAt: new Date() })
      .where(eq(mileageReadings.id, readingId));
    if (input.mileage > found.currentMileage) {
      await setOdometer(tx, userId, vehicleId, input.mileage);
    } else if (found.mileage === found.currentMileage) {
      await resyncOdometer(tx, userId, vehicleId);
    }
    return "saved";
  });
}

// Removes a reading. If it was what set the car's odometer, the odometer falls
// back to the newest reading left.
export async function deleteMileageReading(userId: string, vehicleId: string, readingId: string) {
  if (!uuidPattern.test(readingId)) return false;
  return db.transaction(async (tx) => {
    const found = await readingWithCar(tx, userId, vehicleId, readingId);
    if (!found) return false;
    await tx.delete(mileageReadings).where(eq(mileageReadings.id, readingId));
    if (found.mileage === found.currentMileage) await resyncOdometer(tx, userId, vehicleId);
    return true;
  });
}

async function readingWithCar(tx: Tx, userId: string, vehicleId: string, readingId: string) {
  const [found] = await tx
    .select({ mileage: mileageReadings.mileage, currentMileage: vehicles.currentMileage })
    .from(mileageReadings)
    .innerJoin(vehicles, eq(vehicles.id, mileageReadings.vehicleId))
    .where(
      and(
        eq(mileageReadings.id, readingId),
        eq(mileageReadings.vehicleId, vehicleId),
        eq(mileageReadings.userId, userId),
        eq(vehicles.userId, userId),
      ),
    )
    .limit(1);
  return found ?? null;
}

function setOdometer(tx: Tx, userId: string, vehicleId: string, currentMileage: number) {
  return tx
    .update(vehicles)
    .set({ currentMileage })
    .where(and(eq(vehicles.id, vehicleId), eq(vehicles.userId, userId)));
}

// The odometer becomes the newest reading, but never less than a logged service's
// mileage. With nothing left to go on it stays as it is.
async function resyncOdometer(tx: Tx, userId: string, vehicleId: string) {
  const [newest] = await tx
    .select({ mileage: mileageReadings.mileage })
    .from(mileageReadings)
    .where(and(eq(mileageReadings.vehicleId, vehicleId), eq(mileageReadings.userId, userId)))
    .orderBy(desc(mileageReadings.readOn))
    .limit(1);
  const [serviced] = await tx
    .select({ mileage: max(serviceRecords.mileage) })
    .from(serviceRecords)
    .where(and(eq(serviceRecords.vehicleId, vehicleId), eq(serviceRecords.userId, userId)));
  const candidates = [newest?.mileage, serviced?.mileage].filter((m): m is number => m != null);
  if (candidates.length > 0) await setOdometer(tx, userId, vehicleId, Math.max(...candidates));
}

// Returns the previous photo path so the caller can delete the old file.
export async function setVehiclePhoto(userId: string, id: string, photoPath: string | null) {
  const [existing] = await db
    .select({ photoPath: vehicles.photoPath })
    .from(vehicles)
    .where(and(eq(vehicles.id, id), eq(vehicles.userId, userId)))
    .limit(1);
  if (!existing) return undefined;

  await db
    .update(vehicles)
    .set({ photoPath })
    .where(and(eq(vehicles.id, id), eq(vehicles.userId, userId)));
  return existing.photoPath;
}

// The owner types the car's name (or "DELETE") so it can't be removed by a stray tap.
export function removalConfirmed(
  car: { year: number; make: string; model: string; trim: string | null; nickname: string | null },
  typed: string,
) {
  const answer = typed.trim().toLowerCase();
  return answer === (car.nickname ?? vehicleName(car)).toLowerCase() || answer === "delete";
}

export function vehicleName(v: { year: number; make: string; model: string; trim: string | null }) {
  return [v.year, v.make, v.model, v.trim].filter(Boolean).join(" ");
}
