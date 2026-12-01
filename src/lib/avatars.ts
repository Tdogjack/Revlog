import "server-only";
import { randomUUID } from "node:crypto";
import { eq } from "drizzle-orm";
import sharp from "sharp";
import { db } from "@/db";
import { profiles } from "@/db/schema";
import { CONFIRM_EMAIL_FIRST, isEmailVerified } from "@/lib/email-verification";
import { readPhoto } from "@/lib/photos";
import { getProfile } from "@/lib/profiles";
import { claimAction } from "@/lib/rate-limit";
import { createClient } from "@/lib/supabase/server";

// Profile pictures share the public community bucket, so anyone viewing a
// post can load them, and deleting an account already clears them out.
const BUCKET = "community-photos";

// Square, and big enough to stay sharp on the largest avatar (56pt at 3x).
const AVATAR_EDGE = 512;

// Crops to the middle square, so a photo that skipped the cropper still fits
// the circle.
async function squareAvatar(photo: Blob) {
  const output = await sharp(Buffer.from(await photo.arrayBuffer()))
    .rotate()
    .resize({ width: AVATAR_EDGE, height: AVATAR_EDGE, fit: "cover" })
    .webp({ quality: 80 })
    .toBuffer();
  return new Blob([new Uint8Array(output)], { type: "image/webp" });
}

async function removeFile(path: string) {
  const supabase = await createClient();
  await supabase.storage.from(BUCKET).remove([path]);
}

// Sets the profile picture from a form's "photo" field. Returns an error
// message, or null once saved.
export async function changeAvatar(userId: string, formData: FormData) {
  if (!(await isEmailVerified(userId))) return CONFIRM_EMAIL_FIRST;
  const photo = readPhoto(formData);
  if (!photo) return "Choose a photo first.";
  if ("error" in photo) return photo.error;
  const profile = await getProfile(userId);
  if (!profile) return "Choose a username first.";
  if (!(await claimAction(userId, "photo-upload"))) {
    return "You've added a lot of photos today. Try again tomorrow.";
  }

  let avatar: Blob;
  try {
    avatar = await squareAvatar(photo);
  } catch {
    return "That photo couldn't be read. Try a JPG, PNG, or HEIC.";
  }

  // A new name each time, so phones and browsers never show a cached old picture.
  const path = `${userId}/avatar/${randomUUID()}.webp`;
  const supabase = await createClient();
  const { error } = await supabase.storage
    .from(BUCKET)
    .upload(path, avatar, { contentType: "image/webp", cacheControl: "31536000" });
  if (error) return "The photo didn't upload. Try again.";

  await db.update(profiles).set({ avatarPath: path }).where(eq(profiles.userId, userId));
  if (profile.avatarPath) await removeFile(profile.avatarPath);
  return null;
}

export async function removeAvatar(userId: string) {
  const profile = await getProfile(userId);
  if (!profile?.avatarPath) return;
  await db.update(profiles).set({ avatarPath: null }).where(eq(profiles.userId, userId));
  await removeFile(profile.avatarPath);
}
