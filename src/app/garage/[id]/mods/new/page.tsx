import { FormSkeleton } from "@/components/form-skeleton";
import type { Metadata } from "next";
import { BackLink } from "@/components/back-link";
import { redirect } from "next/navigation";
import { Suspense } from "react";
import { requireUser } from "@/lib/auth";
import { isEmailVerified } from "@/lib/email-verification";
import { PHOTO_LIMITS } from "@/lib/gallery";
import { getVehicle, vehicleName } from "@/lib/vehicles";
import { addMod } from "../actions";
import { ModForm } from "./mod-form";

export const metadata: Metadata = { title: "Add a mod · Revlog" };

export default function NewModPage({ params }: PageProps<"/garage/[id]/mods/new">) {
  return (
    <div className="mx-auto max-w-xl">
      <Suspense fallback={<FormSkeleton />}>
        <NewMod params={params} />
      </Suspense>
    </div>
  );
}

async function NewMod({ params }: Pick<PageProps<"/garage/[id]/mods/new">, "params">) {
  const { id } = await params;
  const user = await requireUser();
  const [verified, car] = await Promise.all([isEmailVerified(user.id), getVehicle(user.id, id)]);
  const photosLocked = !verified;
  // A car that isn't this account's (deleted, or from another login) goes
  // back to the garage rather than a dead end.
  if (!car) redirect("/garage");

  return (
    <>
      <BackLink href={`/garage/${car.id}/build`}>{car.nickname ?? vehicleName(car)}</BackLink>
      <h1 className="mt-4 font-display text-4xl font-semibold">Add a mod</h1>
      <ModForm
        action={addMod.bind(null, car.id)}
        currentMileage={car.currentMileage}
        photos={{ vehicleId: car.id, max: PHOTO_LIMITS.mod, locked: photosLocked }}
      />
    </>
  );
}
