"use server";

import { revalidatePath } from "next/cache";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { requireUser } from "@/lib/auth";
import { CURRENT_CAR_COOKIE } from "@/lib/current-car";
import { replaceVehiclePhoto } from "@/lib/gallery";
import { ONBOARDED_COOKIE, SETUP_CAR_COOKIE } from "@/lib/onboarding";
import { buildServicePlan, readAnswers } from "@/lib/service-plan";
import { createVehicle, readVehicleFields, vehicleInput } from "@/lib/vehicles";

const YEAR = 60 * 60 * 24 * 365;

async function markOnboarded() {
  (await cookies()).set(ONBOARDED_COOKIE, "1", {
    httpOnly: true,
    sameSite: "lax",
    secure: process.env.NODE_ENV === "production",
    path: "/",
    maxAge: YEAR,
  });
}

export type StarterCar = {
  id: string;
  year: string;
  make: string;
  model: string;
  mileage: number;
  reminders: number;
};

export type CarState =
  | { error?: string; values?: Record<string, string>; car?: StarterCar }
  | undefined;

// Saves the first car from the same form as adding one from the garage,
// service plan and driving answers included. Unlike that form it answers with
// the car instead of redirecting, so setup can carry on to the photo.
export async function saveStarterCar(_prev: CarState, formData: FormData): Promise<CarState> {
  const user = await requireUser();
  const raw = readVehicleFields((k) => formData.get(k));
  const parsed = vehicleInput.safeParse(raw);
  if (!parsed.success) return { error: parsed.error.issues[0].message, values: raw };

  // Built here rather than sent by the browser, so what's saved can't be altered.
  const plan = buildServicePlan(parsed.data, readAnswers(formData));
  const vehicle = await createVehicle(user.id, parsed.data, plan.items);
  await markOnboarded();
  const cookieStore = await cookies();
  cookieStore.set(CURRENT_CAR_COOKIE, vehicle.id, { path: "/", maxAge: YEAR });
  cookieStore.set(SETUP_CAR_COOKIE, vehicle.id, {
    httpOnly: true,
    sameSite: "lax",
    secure: process.env.NODE_ENV === "production",
    path: "/welcome",
    maxAge: 60 * 60 * 24,
  });
  revalidatePath("/garage", "layout");

  return {
    car: {
      id: vehicle.id,
      year: String(parsed.data.year),
      make: parsed.data.make,
      model: parsed.data.model,
      mileage: parsed.data.currentMileage,
      reminders: plan.items.length,
    },
  };
}

export async function saveStarterPhoto(vehicleId: string, formData: FormData) {
  const user = await requireUser();
  const error = await replaceVehiclePhoto(user.id, vehicleId, formData);
  if (!error) revalidatePath(`/garage/${vehicleId}`, "layout");
  return error;
}

export async function skipSetup() {
  await requireUser();
  await markOnboarded();
  redirect("/garage");
}
