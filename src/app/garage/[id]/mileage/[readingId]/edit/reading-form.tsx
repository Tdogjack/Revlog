"use client";

import { useActionState } from "react";
import { Trash2 } from "lucide-react";
import { editReading, removeReading, type ReadingFormState } from "../../actions";

const inputClass = "field mt-1";

export function ReadingForm({
  vehicleId,
  readingId,
  initial,
}: {
  vehicleId: string;
  readingId: string;
  initial: { readOn: string; mileage: string };
}) {
  const [state, formAction, pending] = useActionState<ReadingFormState, FormData>(
    editReading.bind(null, vehicleId, readingId),
    undefined,
  );
  const v = state?.values ?? initial;

  return (
    <div className="mt-6 flex flex-col gap-6">
      <form action={formAction} className="flex flex-col gap-4">
        <div className="grid gap-4 sm:grid-cols-2">
          <label className="block">
            <span className="field-label">Date</span>
            <input
              type="date"
              name="readOn"
              required
              defaultValue={v.readOn}
              className={inputClass}
            />
          </label>
          <label className="block">
            <span className="field-label">Mileage</span>
            <input
              name="mileage"
              inputMode="numeric"
              required
              defaultValue={v.mileage}
              className={`${inputClass} readout`}
            />
          </label>
        </div>

        {state?.error && (
          <p role="alert" className="text-sm text-overdue">
            {state.error}
          </p>
        )}

        <button type="submit" disabled={pending} className="btn btn-primary btn-lg w-full">
          {pending ? "Saving…" : "Save changes"}
        </button>
      </form>

      <form
        action={removeReading.bind(null, vehicleId, readingId)}
        onSubmit={(e) => {
          if (!confirm("Delete this odometer reading?")) e.preventDefault();
        }}
        className="border-t border-rule pt-6"
      >
        <button type="submit" className="btn btn-danger w-full sm:w-auto">
          <Trash2 className="h-4 w-4" aria-hidden />
          Delete reading
        </button>
      </form>
    </div>
  );
}
