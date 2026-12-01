"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { requireUser } from "@/lib/auth";
import { deleteMileageReading, editMileageReading, readingInput } from "@/lib/vehicles";

export type ReadingFormState = { error?: string; values?: Record<string, string> } | undefined;

export async function editReading(
  vehicleId: string,
  readingId: string,
  _prev: ReadingFormState,
  formData: FormData,
): Promise<ReadingFormState> {
  const user = await requireUser();
  const values = {
    readOn: String(formData.get("readOn") ?? ""),
    mileage: String(formData.get("mileage") ?? ""),
  };
  const parsed = readingInput.safeParse(values);
  if (!parsed.success) return { error: parsed.error.issues[0].message, values };
  const result = await editMileageReading(user.id, vehicleId, readingId, parsed.data);
  if (result === "missing") return { error: "That reading wasn't found.", values };
  if (result === "taken") return { error: "There's already a reading on that date.", values };
  revalidatePath(`/garage/${vehicleId}`, "layout");
  revalidatePath("/garage");
  redirect(`/garage/${vehicleId}`);
}

export async function removeReading(vehicleId: string, readingId: string) {
  const user = await requireUser();
  await deleteMileageReading(user.id, vehicleId, readingId);
  revalidatePath(`/garage/${vehicleId}`, "layout");
  revalidatePath("/garage");
  redirect(`/garage/${vehicleId}`);
}
