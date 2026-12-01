import { authed, fail, ok, readBody } from "@/lib/api";
import { deleteMileageReading, editMileageReading, readingInput } from "@/lib/vehicles";

type Params = { id: string; readingId: string };

export const PUT = authed<Params>(async ({ user, request, params }) => {
  const body = await readBody(request);
  const parsed = readingInput.safeParse({ readOn: body.readOn, mileage: body.mileage });
  if (!parsed.success) return fail(parsed.error.issues[0].message);
  const result = await editMileageReading(user.id, params.id, params.readingId, parsed.data);
  if (result === "missing") return fail("That reading wasn't found.", 404);
  if (result === "taken") return fail("There's already a reading on that date.");
  return ok({});
});

export const DELETE = authed<Params>(async ({ user, params }) => {
  const found = await deleteMileageReading(user.id, params.id, params.readingId);
  if (!found) return fail("That reading wasn't found.", 404);
  return ok({});
});
