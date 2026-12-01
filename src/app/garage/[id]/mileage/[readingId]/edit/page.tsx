import type { Metadata } from "next";
import { notFound, redirect } from "next/navigation";
import { Suspense } from "react";
import { BackLink } from "@/components/back-link";
import { FormSkeleton } from "@/components/form-skeleton";
import { requireUser } from "@/lib/auth";
import { getMileageReading, getVehicle, vehicleName } from "@/lib/vehicles";
import { ReadingForm } from "./reading-form";

export const metadata: Metadata = { title: "Edit odometer reading · Revlog" };

type Props = PageProps<"/garage/[id]/mileage/[readingId]/edit">;

export default function EditReadingPage({ params }: Props) {
  return (
    <div className="mx-auto max-w-xl">
      <Suspense fallback={<FormSkeleton />}>
        <EditReading params={params} />
      </Suspense>
    </div>
  );
}

async function EditReading({ params }: Pick<Props, "params">) {
  const { id, readingId } = await params;
  const user = await requireUser();
  const car = await getVehicle(user.id, id);
  if (!car) redirect("/garage");
  const reading = await getMileageReading(user.id, car.id, readingId);
  if (!reading) notFound();

  return (
    <>
      <BackLink href={`/garage/${car.id}`}>{car.nickname ?? vehicleName(car)}</BackLink>
      <h1 className="mt-4 font-display text-4xl font-semibold">Edit odometer reading</h1>
      <p className="mt-2 text-sm text-steel">
        Fix a typo or the date. Deleting the newest reading moves the car&apos;s odometer back to
        the one before it.
      </p>
      <ReadingForm
        vehicleId={car.id}
        readingId={reading.id}
        initial={{ readOn: reading.readOn, mileage: reading.mileage.toString() }}
      />
    </>
  );
}
