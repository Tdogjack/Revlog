import { FormSkeleton } from "@/components/form-skeleton";
import type { Metadata } from "next";
import { BackLink } from "@/components/back-link";
import { redirect } from "next/navigation";
import { Suspense } from "react";
import { requireUser } from "@/lib/auth";
import { getVehicle, vehicleName } from "@/lib/vehicles";
import { editVehicle } from "../../actions";
import { VehicleForm } from "../../new/vehicle-form";

export const metadata: Metadata = { title: "Edit car · Revlog" };

type Props = PageProps<"/garage/[id]/edit">;

export default function EditVehiclePage({ params }: Props) {
  return (
    <div className="mx-auto max-w-xl">
      <Suspense fallback={<FormSkeleton />}>
        <EditVehicle params={params} />
      </Suspense>
    </div>
  );
}

async function EditVehicle({ params }: Pick<Props, "params">) {
  const { id } = await params;
  const user = await requireUser();
  const car = await getVehicle(user.id, id);
  // A car that isn't this account's (deleted, or from another login) goes
  // back to the garage rather than a dead end.
  if (!car) redirect("/garage");

  return (
    <>
      <BackLink href={`/garage/${car.id}`}>{car.nickname ?? vehicleName(car)}</BackLink>
      <h1 className="mt-4 font-display text-4xl font-semibold">Edit car</h1>
      <VehicleForm
        action={editVehicle.bind(null, car.id)}
        submitLabel="Save changes"
        pendingLabel="Saving…"
        initial={{
          year: String(car.year),
          make: car.make,
          model: car.model,
          trim: car.trim ?? "",
          nickname: car.nickname ?? "",
          vin: car.vin ?? "",
          currentMileage: String(car.currentMileage),
          builtYear: car.builtOn?.slice(0, 4) ?? "",
          builtMonth: car.builtOn?.slice(5, 7) ?? "",
        }}
      />
    </>
  );
}
