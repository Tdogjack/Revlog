import { sql } from "drizzle-orm";
import {
  boolean,
  check,
  date,
  index,
  integer,
  numeric,
  pgEnum,
  pgPolicy,
  pgTable,
  text,
  timestamp,
  uniqueIndex,
  uuid,
} from "drizzle-orm/pg-core";
import { authenticatedRole, authUid, authUsers } from "drizzle-orm/supabase";

// Every table carries user_id so row-level security can lock rows to their owner.
// Server code connects as the database owner (bypassing RLS), so it must still
// filter by user; RLS protects any direct access through the Supabase client.
const ownerColumns = {
  id: uuid("id").primaryKey().defaultRandom(),
  userId: uuid("user_id")
    .notNull()
    .default(sql`auth.uid()`)
    .references(() => authUsers.id, { onDelete: "cascade" }),
  createdAt: timestamp("created_at", { withTimezone: true }).notNull().defaultNow(),
  updatedAt: timestamp("updated_at", { withTimezone: true })
    .notNull()
    .defaultNow()
    .$onUpdate(() => new Date()),
};

const ownerPolicy = (table: string) =>
  pgPolicy(`${table}_owner_all`, {
    for: "all",
    to: authenticatedRole,
    using: sql`${authUid} = user_id`,
    withCheck: sql`${authUid} = user_id`,
  });

// For rows that enforce a cap: users can read their own, but only the server
// writes them, so nobody can delete rows to reset their limit.
const ownerReadPolicy = (table: string, name = `${table}_owner_select`) =>
  pgPolicy(name, {
    for: "select",
    to: authenticatedRole,
    using: sql`${authUid} = user_id`,
  });

export const vehicles = pgTable(
  "vehicles",
  {
    ...ownerColumns,
    year: integer("year").notNull(),
    make: text("make").notNull(),
    model: text("model").notNull(),
    trim: text("trim"),
    nickname: text("nickname"),
    vin: text("vin"),
    currentMileage: integer("current_mileage").notNull().default(0),
    photoPath: text("photo_path"),
    // Build date from the door jamb sticker, when the owner knows it.
    builtOn: date("built_on"),
    // Favorites list first; then the user's own order (null until they reorder).
    favorite: boolean("favorite").notNull().default(false),
    position: integer("position"),
  },
  (t) => [
    index("vehicles_user_idx").on(t.userId),
    ownerPolicy("vehicles"),
  ],
).enableRLS();

export const serviceRecords = pgTable(
  "service_records",
  {
    ...ownerColumns,
    vehicleId: uuid("vehicle_id")
      .notNull()
      .references(() => vehicles.id, { onDelete: "cascade" }),
    category: text("category").notNull(), // oil, brakes, tires, ...
    title: text("title").notNull(),
    servicedOn: date("serviced_on").notNull(),
    mileage: integer("mileage"),
    cost: numeric("cost", { precision: 10, scale: 2 }),
    shop: text("shop"),
    notes: text("notes"),
  },
  (t) => [
    index("service_records_vehicle_idx").on(t.vehicleId, t.servicedOn),
    index("service_records_user_idx").on(t.userId),
    ownerPolicy("service_records"),
  ],
).enableRLS();

// Odometer readings over time, one per car per day, for the mileage graph.
// Written whenever the owner sets the car's mileage.
export const mileageReadings = pgTable(
  "mileage_readings",
  {
    ...ownerColumns,
    vehicleId: uuid("vehicle_id")
      .notNull()
      .references(() => vehicles.id, { onDelete: "cascade" }),
    readOn: date("read_on").notNull(),
    mileage: integer("mileage").notNull(),
  },
  (t) => [
    uniqueIndex("mileage_readings_vehicle_day_idx").on(t.vehicleId, t.readOn),
    index("mileage_readings_user_idx").on(t.userId),
    ownerPolicy("mileage_readings"),
  ],
).enableRLS();

// User-created service types, like "Transmission fluid". Service records and
// reminders refer to a type by key: a built-in slug ("oil") or one of these ids.
export const serviceTypes = pgTable(
  "service_types",
  {
    ...ownerColumns,
    name: text("name").notNull(),
  },
  (t) => [
    uniqueIndex("service_types_user_name_idx").on(t.userId, sql`lower(${t.name})`),
    ownerPolicy("service_types"),
  ],
).enableRLS();

export const modStatus = pgEnum("mod_status", ["planned", "installed", "removed"]);

export const mods = pgTable(
  "mods",
  {
    ...ownerColumns,
    vehicleId: uuid("vehicle_id")
      .notNull()
      .references(() => vehicles.id, { onDelete: "cascade" }),
    part: text("part").notNull(),
    brand: text("brand"),
    category: text("category"), // intake, suspension, wheels, ...
    status: modStatus("status").notNull().default("planned"),
    cost: numeric("cost", { precision: 10, scale: 2 }),
    installedOn: date("installed_on"),
    installedMileage: integer("installed_mileage"),
    notes: text("notes"),
  },
  (t) => [
    index("mods_vehicle_idx").on(t.vehicleId),
    index("mods_user_idx").on(t.userId),
    ownerPolicy("mods"),
  ],
).enableRLS();

export const reminders = pgTable(
  "reminders",
  {
    ...ownerColumns,
    vehicleId: uuid("vehicle_id")
      .notNull()
      .references(() => vehicles.id, { onDelete: "cascade" }),
    task: text("task").notNull(),
    // When set, logging a service record of this category resets the reminder.
    serviceCategory: text("service_category"),
    intervalMiles: integer("interval_miles"),
    intervalMonths: integer("interval_months"),
    lastDoneOn: date("last_done_on"),
    lastDoneMileage: integer("last_done_mileage"),
    // Set on reminders added with a new car: its history is unknown until a
    // service is logged, or the owner clears this by saying it's never been done.
    startedOn: date("started_on"),
    lastNotifiedAt: timestamp("last_notified_at", { withTimezone: true }),
  },
  (t) => [
    index("reminders_vehicle_idx").on(t.vehicleId),
    index("reminders_user_idx").on(t.userId),
    ownerPolicy("reminders"),
  ],
).enableRLS();

// Parts used for a service or wanted/used for a mod. Each part belongs to
// exactly one mod or one service record. With trackPrice on, a daily job
// reads the price from the link and records it in part_prices.
export const parts = pgTable(
  "parts",
  {
    ...ownerColumns,
    vehicleId: uuid("vehicle_id")
      .notNull()
      .references(() => vehicles.id, { onDelete: "cascade" }),
    modId: uuid("mod_id").references(() => mods.id, { onDelete: "cascade" }),
    serviceRecordId: uuid("service_record_id").references(() => serviceRecords.id, {
      onDelete: "cascade",
    }),
    name: text("name").notNull(),
    url: text("url"),
    quantity: integer("quantity").notNull().default(1),
    // The price the user entered, or the latest one found at the link.
    price: numeric("price", { precision: 10, scale: 2 }),
    currency: text("currency"),
    trackPrice: boolean("track_price").notNull().default(false),
    lastCheckedAt: timestamp("last_checked_at", { withTimezone: true }),
    lastCheckError: text("last_check_error"),
  },
  (t) => [
    check(
      "parts_one_parent",
      sql`(${t.modId} is not null)::int + (${t.serviceRecordId} is not null)::int = 1`,
    ),
    index("parts_vehicle_idx").on(t.vehicleId),
    index("parts_mod_idx").on(t.modId),
    index("parts_service_record_idx").on(t.serviceRecordId),
    ownerPolicy("parts"),
  ],
).enableRLS();

export const partPrices = pgTable(
  "part_prices",
  {
    ...ownerColumns,
    partId: uuid("part_id")
      .notNull()
      .references(() => parts.id, { onDelete: "cascade" }),
    price: numeric("price", { precision: 10, scale: 2 }).notNull(),
    currency: text("currency"),
  },
  (t) => [
    index("part_prices_part_idx").on(t.partId),
    ownerPolicy("part_prices"),
  ],
).enableRLS();

// One row per user who has changed their email preferences; no row means
// the defaults (reminder emails on).
export const emailSettings = pgTable(
  "email_settings",
  {
    userId: uuid("user_id")
      .primaryKey()
      .default(sql`auth.uid()`)
      .references(() => authUsers.id, { onDelete: "cascade" }),
    reminderEmails: boolean("reminder_emails").notNull().default(true),
    // Push reminders go to every phone in push_tokens; this turns them off
    // without the phone having to forget its token.
    pushReminders: boolean("push_reminders").notNull().default(true),
    // When set, a reminder counts as due soon once this share of its mileage
    // interval is used (e.g. 80 = 80%), in place of the 500-mile rule.
    reminderPercent: integer("reminder_percent"),
    updatedAt: timestamp("updated_at", { withTimezone: true })
      .notNull()
      .defaultNow()
      .$onUpdate(() => new Date()),
  },
  () => [ownerPolicy("email_settings")],
).enableRLS();

// Expo push tokens for phones signed in to the app. A token belongs to one
// user at a time: signing in as someone else on the same phone moves it.
// Users can read their own; only the server writes them.
export const pushTokens = pgTable(
  "push_tokens",
  {
    ...ownerColumns,
    token: text("token").notNull(),
    platform: text("platform").notNull(),
  },
  (t) => [
    uniqueIndex("push_tokens_token_idx").on(t.token),
    index("push_tokens_user_idx").on(t.userId),
    ownerReadPolicy("push_tokens"),
  ],
).enableRLS();

// Receipts and photos live in Supabase Storage; this table points at them.
export const attachments = pgTable(
  "attachments",
  {
    ...ownerColumns,
    serviceRecordId: uuid("service_record_id").references(() => serviceRecords.id, {
      onDelete: "cascade",
    }),
    modId: uuid("mod_id").references(() => mods.id, { onDelete: "cascade" }),
    storagePath: text("storage_path").notNull(),
    fileName: text("file_name").notNull(),
    contentType: text("content_type"),
  },
  (t) => [
    index("attachments_service_record_idx").on(t.serviceRecordId),
    index("attachments_mod_idx").on(t.modId),
    ownerPolicy("attachments"),
  ],
).enableRLS();

// One row per receipt scan, so each user gets a daily cap on AI calls.
export const receiptScans = pgTable(
  "receipt_scans",
  {
    ...ownerColumns,
  },
  (t) => [
    index("receipt_scans_user_created_idx").on(t.userId, t.createdAt),
    // Keeps its old name from when users could also write it.
    ownerReadPolicy("receipt_scans", "receipt_scans_owner_all"),
  ],
).enableRLS();

// One row per capped action (photo upload, price check, email), so each user
// gets a limit per time window. Old rows are pruned as new ones are added.
export const rateEvents = pgTable(
  "rate_events",
  {
    ...ownerColumns,
    action: text("action").notNull(),
  },
  (t) => [
    index("rate_events_user_action_created_idx").on(t.userId, t.action, t.createdAt),
    ownerReadPolicy("rate_events"),
  ],
).enableRLS();

// A row means the user proved they own their email by opening a link sent to
// it. Accounts work without one, but photo uploads and scans need it. Users
// can only read their own row; the server writes it after a link is opened.
export const emailVerifications = pgTable(
  "email_verifications",
  {
    userId: uuid("user_id")
      .primaryKey()
      .references(() => authUsers.id, { onDelete: "cascade" }),
    verifiedAt: timestamp("verified_at", { withTimezone: true }).notNull().defaultNow(),
  },
  () => [
    pgPolicy("email_verifications_owner_select", {
      for: "select",
      to: authenticatedRole,
      using: sql`${authUid} = user_id`,
    }),
  ],
).enableRLS();

// Public identity for community features. Usernames are stored lowercase.
export const profiles = pgTable(
  "profiles",
  {
    userId: uuid("user_id")
      .primaryKey()
      .default(sql`auth.uid()`)
      .references(() => authUsers.id, { onDelete: "cascade" }),
    username: text("username").notNull(),
    // Profile picture in the public community-photos bucket, at
    // <user_id>/avatar/<file>. Null shows the first letter of the username.
    avatarPath: text("avatar_path"),
    createdAt: timestamp("created_at", { withTimezone: true }).notNull().defaultNow(),
  },
  (t) => [uniqueIndex("profiles_username_idx").on(t.username), ownerPolicy("profiles")],
).enableRLS();

// Private photos in the vehicle-photos bucket: the build library (no mod or
// record), photos of a mod, or receipts for a service record.
export const photos = pgTable(
  "photos",
  {
    ...ownerColumns,
    vehicleId: uuid("vehicle_id")
      .notNull()
      .references(() => vehicles.id, { onDelete: "cascade" }),
    modId: uuid("mod_id").references(() => mods.id, { onDelete: "cascade" }),
    serviceRecordId: uuid("service_record_id").references(() => serviceRecords.id, {
      onDelete: "cascade",
    }),
    storagePath: text("storage_path").notNull(),
    caption: text("caption"),
  },
  (t) => [
    check("photos_one_parent", sql`num_nonnulls(${t.modId}, ${t.serviceRecordId}) <= 1`),
    index("photos_vehicle_idx").on(t.vehicleId),
    index("photos_mod_idx").on(t.modId),
    index("photos_service_record_idx").on(t.serviceRecordId),
    ownerPolicy("photos"),
  ],
).enableRLS();

export const postKind = pgEnum("post_kind", ["build", "mod"]);

// Community posts. Anyone can read them (through the server); only the
// owner can change them.
export const posts = pgTable(
  "posts",
  {
    ...ownerColumns,
    vehicleId: uuid("vehicle_id")
      .notNull()
      .references(() => vehicles.id, { onDelete: "cascade" }),
    modId: uuid("mod_id").references(() => mods.id, { onDelete: "set null" }),
    kind: postKind("kind").notNull(),
    // What the post is about (see post-tags.ts); kind says whether it's tied to a mod.
    // A "build" tag marks the car's public build, which is kept up to date.
    tag: text("tag").notNull().default("build"),
    title: text("title").notNull(),
    body: text("body"),
    // When on, the post lists the mod's (or build's) parts with their links.
    showParts: boolean("show_parts").notNull().default(false),
  },
  (t) => [
    // One public build per car.
    uniqueIndex("posts_one_build_per_car_idx")
      .on(t.vehicleId)
      .where(sql`${t.tag} = 'build'`),
    index("posts_created_idx").on(t.createdAt),
    index("posts_user_idx").on(t.userId),
    index("posts_vehicle_idx").on(t.vehicleId),
    index("posts_mod_idx").on(t.modId),
    ownerPolicy("posts"),
  ],
).enableRLS();

// Public copies of photos attached to a post, in the community-photos bucket.
export const postPhotos = pgTable(
  "post_photos",
  {
    ...ownerColumns,
    postId: uuid("post_id")
      .notNull()
      .references(() => posts.id, { onDelete: "cascade" }),
    storagePath: text("storage_path").notNull(),
    position: integer("position").notNull().default(0),
  },
  (t) => [
    index("post_photos_post_idx").on(t.postId, t.position),
    ownerPolicy("post_photos"),
  ],
).enableRLS();

// One like per person per post.
export const postLikes = pgTable(
  "post_likes",
  {
    ...ownerColumns,
    postId: uuid("post_id")
      .notNull()
      .references(() => posts.id, { onDelete: "cascade" }),
  },
  (t) => [
    uniqueIndex("post_likes_post_user_idx").on(t.postId, t.userId),
    ownerPolicy("post_likes"),
  ],
).enableRLS();

export const postComments = pgTable(
  "post_comments",
  {
    ...ownerColumns,
    postId: uuid("post_id")
      .notNull()
      .references(() => posts.id, { onDelete: "cascade" }),
    body: text("body").notNull(),
  },
  (t) => [index("post_comments_post_idx").on(t.postId, t.createdAt), ownerPolicy("post_comments")],
).enableRLS();

// People a user has chosen not to see. user_id is the one who blocked.
export const userBlocks = pgTable(
  "user_blocks",
  {
    ...ownerColumns,
    blockedUserId: uuid("blocked_user_id")
      .notNull()
      .references(() => authUsers.id, { onDelete: "cascade" }),
  },
  (t) => [
    uniqueIndex("user_blocks_pair_idx").on(t.userId, t.blockedUserId),
    index("user_blocks_blocked_idx").on(t.blockedUserId),
    check("user_blocks_not_self", sql`${t.userId} <> ${t.blockedUserId}`),
    ownerPolicy("user_blocks"),
  ],
).enableRLS();

export const reportTarget = pgEnum("report_target", ["post", "comment", "user"]);
export const reportStatus = pgEnum("report_status", ["open", "actioned", "dismissed"]);

// Reports of posts, comments, and accounts. The reported text is copied in, so
// a report still makes sense after the content is deleted, and the report
// outlives both accounts with the people unlinked. Reporters can read and add
// their own rows; only the server resolves them.
export const contentReports = pgTable(
  "content_reports",
  {
    id: uuid("id").primaryKey().defaultRandom(),
    reporterId: uuid("reporter_id")
      .default(sql`auth.uid()`)
      .references(() => authUsers.id, { onDelete: "set null" }),
    createdAt: timestamp("created_at", { withTimezone: true }).notNull().defaultNow(),
    targetType: reportTarget("target_type").notNull(),
    // The post, comment, or user id. Not a foreign key, since reports outlive it.
    targetId: uuid("target_id").notNull(),
    reportedUserId: uuid("reported_user_id").references(() => authUsers.id, {
      onDelete: "set null",
    }),
    reportedUsername: text("reported_username").notNull(),
    targetPath: text("target_path").notNull(),
    contentSnapshot: text("content_snapshot"),
    reason: text("reason").notNull(),
    details: text("details"),
    status: reportStatus("status").notNull().default("open"),
    resolvedAt: timestamp("resolved_at", { withTimezone: true }),
  },
  (t) => [
    uniqueIndex("content_reports_once_idx").on(t.reporterId, t.targetType, t.targetId),
    index("content_reports_target_idx").on(t.targetType, t.targetId, t.status),
    index("content_reports_status_idx").on(t.status, t.createdAt),
    pgPolicy("content_reports_reporter_select", {
      for: "select",
      to: authenticatedRole,
      using: sql`${authUid} = reporter_id`,
    }),
    pgPolicy("content_reports_reporter_insert", {
      for: "insert",
      to: authenticatedRole,
      withCheck: sql`${authUid} = reporter_id`,
    }),
  ],
).enableRLS();

// Accounts barred from the community. Kept apart from profiles, which users can
// write to, and readable only by the server (RLS on, no policies).
export const accountSuspensions = pgTable("account_suspensions", {
  userId: uuid("user_id")
    .primaryKey()
    .references(() => authUsers.id, { onDelete: "cascade" }),
  createdAt: timestamp("created_at", { withTimezone: true }).notNull().defaultNow(),
}).enableRLS();

// A row means the user allowed their scans to be sent to Anthropic. Removing
// it in Settings withdraws that permission.
export const aiConsents = pgTable(
  "ai_consents",
  {
    userId: uuid("user_id")
      .primaryKey()
      .default(sql`auth.uid()`)
      .references(() => authUsers.id, { onDelete: "cascade" }),
    grantedAt: timestamp("granted_at", { withTimezone: true }).notNull().defaultNow(),
  },
  () => [ownerPolicy("ai_consents")],
).enableRLS();

export type Vehicle = typeof vehicles.$inferSelect;
export type ServiceRecord = typeof serviceRecords.$inferSelect;
export type Mod = typeof mods.$inferSelect;
export type Reminder = typeof reminders.$inferSelect;
export type ServiceType = typeof serviceTypes.$inferSelect;
export type MileageReading = typeof mileageReadings.$inferSelect;
export type Part = typeof parts.$inferSelect;
export type PartPrice = typeof partPrices.$inferSelect;
export type Attachment = typeof attachments.$inferSelect;
export type Profile = typeof profiles.$inferSelect;
export type Photo = typeof photos.$inferSelect;
export type Post = typeof posts.$inferSelect;
