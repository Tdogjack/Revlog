// Set once a new account finishes or skips setup, so an empty garage shows
// its own empty state instead of sending them back to /welcome.
export const ONBOARDED_COOKIE = "revlog-onboarded";

// The car saved during setup. Saving it sets cookies, which makes Next render
// /welcome again on the spot; this keeps that render (and a reload) on setup
// instead of treating the account as one that already has a garage.
export const SETUP_CAR_COOKIE = "revlog-setup-car";

export const GOALS = ["maintenance", "mods", "spending", "records", "share"] as const;
export type Goal = (typeof GOALS)[number];

export const isGoal = (value: unknown): value is Goal =>
  typeof value === "string" && (GOALS as readonly string[]).includes(value);
