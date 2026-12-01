import { authed, fail, ok } from "@/lib/api";
import { refreshCommunity } from "@/lib/api-community";
import { changeAvatar, removeAvatar } from "@/lib/avatars";
import { avatarUrl } from "@/lib/community";
import { getProfile } from "@/lib/profiles";

// Multipart, with the picture in "photo". Answers with the new link.
export const POST = authed(async ({ user, request }) => {
  const error = await changeAvatar(user.id, await request.formData());
  if (error) return fail(error);
  refreshCommunity();
  const profile = await getProfile(user.id);
  return ok({ avatarUrl: avatarUrl(profile?.avatarPath ?? null) });
});

export const DELETE = authed(async ({ user }) => {
  await removeAvatar(user.id);
  refreshCommunity();
  return ok({ avatarUrl: null });
});
