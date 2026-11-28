import type { Metadata } from "next";
import { cookies } from "next/headers";
import { redirect } from "next/navigation";
import { Suspense } from "react";
import { requireUser } from "@/lib/auth";
import { isEmailVerified } from "@/lib/email-verification";
import { SETUP_CAR_COOKIE } from "@/lib/onboarding";
import { listReminders } from "@/lib/reminder-store";
import { getVehicle, listVehicles } from "@/lib/vehicles";
import type { StarterCar } from "./actions";
import { Onboarding } from "./onboarding";

export const metadata: Metadata = { title: "Set up your garage · Revlog" };

// First-run setup for a new account: what they're here for, their first car,
// a photo, and where to start logging.
export default function WelcomePage({ searchParams }: PageProps<"/welcome">) {
  return (
    <Suspense fallback={<div className="flex-1" aria-busy="true" />}>
      <Setup searchParams={searchParams} />
    </Suspense>
  );
}

async function Setup({ searchParams }: Pick<PageProps<"/welcome">, "searchParams">) {
  const [user, { car: carParam }, cookieStore] = await Promise.all([
    requireUser(),
    searchParams,
    cookies(),
  ]);
  const canUpload = await isEmailVerified(user.id);

  // Once the car is saved, setup carries on with it: through the render that
  // saving triggers, and a reload, which picks up at the photo step.
  const setupCarId =
    typeof carParam === "string" ? carParam : cookieStore.get(SETUP_CAR_COOKIE)?.value;
  if (setupCarId) {
    const car = await getVehicle(user.id, setupCarId);
    if (car) {
      const reminders = await listReminders(user.id, car.id);
      const resumed: StarterCar = {
        id: car.id,
        year: String(car.year),
        make: car.make,
        model: car.model,
        mileage: car.currentMileage,
        reminders: reminders.length,
      };
      return <Onboarding canUpload={canUpload} resumed={resumed} />;
    }
  }

  // Setup is for an empty garage. Anyone with a car adds the next from the garage.
  if ((await listVehicles(user.id)).length > 0) redirect("/garage");
  return <Onboarding canUpload={canUpload} />;
}
