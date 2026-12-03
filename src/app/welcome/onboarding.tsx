"use client";

import Link from "next/link";
import {
  useCallback,
  useEffect,
  useRef,
  useState,
  useTransition,
} from "react";
import {
  ArrowLeft,
  Camera,
  Car,
  Check,
  ChevronRight,
  Cog,
  FileText,
  Gauge,
  Receipt,
  Share2,
  Upload,
  Wrench,
} from "lucide-react";
import { ConfirmEmailNote } from "@/components/confirm-email-note";
import { editPhotos } from "@/components/photo-editor";
import { VehicleForm } from "@/app/garage/new/vehicle-form";
import type { Goal } from "@/lib/onboarding";
import { PHOTO_ACCEPT, toBrowserImage, withResizedPhoto } from "@/lib/resize-image";
import { useFileDrop } from "@/lib/use-file-drop";
import {
  saveStarterCar,
  saveStarterPhoto,
  skipSetup,
  type CarState,
  type StarterCar,
} from "./actions";

const STEPS = ["hello", "goal", "car", "photo", "build", "start"] as const;
type Step = (typeof STEPS)[number];

const GOAL_OPTIONS: { value: Goal; icon: typeof Wrench; title: string; hint: string }[] = [
  {
    value: "maintenance",
    icon: Wrench,
    title: "Keep up with maintenance",
    hint: "Reminders before a service is due",
  },
  { value: "mods", icon: Cog, title: "Track my mods", hint: "Every part, when it went on" },
  {
    value: "spending",
    icon: Receipt,
    title: "Know what I spend",
    hint: "Parts and service, added up",
  },
  {
    value: "records",
    icon: FileText,
    title: "Keep a record for resale",
    hint: "A full history for the next owner",
  },
  {
    value: "share",
    icon: Share2,
    title: "Share my build",
    hint: "Post it to the Revlog community",
  },
];

const formatMiles = (n: number) => n.toLocaleString("en-US");

export function Onboarding({ canUpload, resumed }: { canUpload: boolean; resumed?: StarterCar }) {
  const [step, setStep] = useState<Step>(resumed ? "photo" : "hello");
  // Steps slide in once the person moves; the first one is simply there.
  const [moved, setMoved] = useState(false);
  const go = (next: Step) => {
    setMoved(true);
    setStep(next);
  };
  const [goals, setGoals] = useState<Goal[]>([]);
  const [car, setCar] = useState<StarterCar | null>(resumed ?? null);
  const [photo, setPhoto] = useState<string | null>(null);
  const headingRef = useRef<HTMLHeadingElement>(null);
  const firstRender = useRef(true);
  const index = STEPS.indexOf(step);
  // The car form has side-by-side fields, so its step gets more room.
  const width = step === "car" ? "max-w-xl" : "max-w-md";

  // Each step announces itself: focus lands on its heading, not the page top.
  useEffect(() => {
    if (firstRender.current) {
      firstRender.current = false;
      return;
    }
    headingRef.current?.focus();
  }, [step]);

  // Before the car is saved, stepping back is free. After, the car exists,
  // so going back to its form would add a second one.
  const back: Step | null =
    step === "goal" ? "hello" : step === "car" ? "goal" : step === "start" ? "build" : null;

  return (
    <div className="flex flex-1 flex-col pt-[env(safe-area-inset-top)] pb-[env(safe-area-inset-bottom)]">
      <header
        className={`mx-auto flex w-full items-center gap-3 px-4 pt-4 ${width}`}
      >
        <div className="flex w-10 shrink-0 justify-start">
          {back ? (
            <button
              type="button"
              onClick={() => go(back)}
              className="icon-btn -ml-2"
              aria-label="Back"
            >
              <ArrowLeft className="h-5 w-5" aria-hidden />
            </button>
          ) : (
            <Gauge className="h-6 w-6 text-redline" aria-hidden />
          )}
        </div>
        <Progress index={index} />
        <div className="flex w-10 shrink-0 justify-end">
          {!car && (
            <form action={skipSetup}>
              <button type="submit" className="nav-link -mr-2 text-sm text-steel">
                Skip
              </button>
            </form>
          )}
        </div>
      </header>

      <main className={`mx-auto flex w-full flex-1 flex-col justify-center px-4 py-10 ${width}`}>
        <div key={step} className={moved ? "preview-in" : undefined}>
          {step === "hello" && (
            <Hello headingRef={headingRef} onNext={() => go("goal")} />
          )}
          {step === "goal" && (
            <GoalStep
              headingRef={headingRef}
              picked={goals}
              onChange={setGoals}
              onNext={() => go("car")}
            />
          )}
          {step === "car" && (
            <CarStep
              headingRef={headingRef}
              canUpload={canUpload}
              onSaved={(saved) => {
                setCar(saved);
                // A reload from here on resumes with this car.
                window.history.replaceState(null, "", `/welcome?car=${saved.id}`);
                go("photo");
              }}
            />
          )}
          {step === "photo" && car && (
            <PhotoStep
              headingRef={headingRef}
              car={car}
              canUpload={canUpload}
              onDone={(url) => {
                setPhoto(url);
                go("build");
              }}
            />
          )}
          {step === "build" && car && (
            <BuildStep headingRef={headingRef} car={car} photo={photo} onNext={() => go("start")} />
          )}
          {step === "start" && car && (
            <StartStep headingRef={headingRef} car={car} goals={goals} canUpload={canUpload} />
          )}
        </div>
      </main>
    </div>
  );
}

// Six segments, lit as each step is reached, like the gauges on a car's page.
function Progress({ index }: { index: number }) {
  return (
    <div
      role="progressbar"
      aria-label="Setup progress"
      aria-valuemin={1}
      aria-valuemax={STEPS.length}
      aria-valuenow={index + 1}
      aria-valuetext={`Step ${index + 1} of ${STEPS.length}`}
      className="grid flex-1 grid-cols-6 gap-1"
    >
      {STEPS.map((s, i) => (
        <i
          key={s}
          className={`h-1.5 rounded-[2px] transition-colors duration-300 ${i <= index ? "bg-redline" : "bg-graphite"}`}
        />
      ))}
    </div>
  );
}

type HeadingRef = React.RefObject<HTMLHeadingElement | null>;

function StepHeading({
  headingRef,
  title,
  children,
}: {
  headingRef: HeadingRef;
  title: string;
  children?: React.ReactNode;
}) {
  return (
    <div className="mb-8">
      <h1
        ref={headingRef}
        tabIndex={-1}
        className="font-display text-3xl font-semibold text-balance outline-none sm:text-4xl"
      >
        {title}
      </h1>
      {children && <p className="mt-3 text-pretty text-steel">{children}</p>}
    </div>
  );
}

/* The build card: the car, its odometer, and what's been logged. The welcome
   step fills it with a sample so a new owner sees what they're building. */
type CardProps = {
  name: string;
  mileage: number;
  reminders: number;
  spent: string;
  entries?: { label: string; meta: string; kind: "service" | "mod" }[];
};

function BuildCard({ name, mileage, reminders, spent, entries }: CardProps) {
  return (
    <div className="rounded-2xl border border-graphite bg-panel p-5">
      <p className="font-display text-xl leading-tight font-semibold">{name}</p>
      <dl className="mt-4 grid grid-cols-3 gap-3 border-t border-rule pt-4">
        <div>
          <dt className="text-xs text-steel">Odometer</dt>
          <dd className="readout mt-0.5 text-lg">
            {formatMiles(mileage)}
            <span className="ml-1 text-xs font-normal text-steel">mi</span>
          </dd>
        </div>
        <div>
          <dt className="text-xs text-steel">Reminders</dt>
          <dd className="readout mt-0.5 text-lg">{reminders}</dd>
        </div>
        <div>
          <dt className="text-xs text-steel">Spent</dt>
          <dd className="readout mt-0.5 text-lg">{spent}</dd>
        </div>
      </dl>
      {entries && (
        <ol className="mt-4 space-y-2.5 border-t border-rule pt-4" aria-label="Recent entries">
          {entries.map((e) => (
            <li key={e.label} className="flex items-center gap-3 text-sm">
              <span
                className="chart-pip shrink-0"
                data-kind={e.kind}
                style={
                  {
                    "--pip": `var(--color-chart-${e.kind === "mod" ? "mods" : "service"})`,
                  } as React.CSSProperties
                }
                aria-hidden
              />
              <span className="min-w-0 flex-1 truncate">{e.label}</span>
              <span className="readout shrink-0 text-xs font-normal text-steel">{e.meta}</span>
            </li>
          ))}
        </ol>
      )}
    </div>
  );
}

function Hello({ headingRef, onNext }: { headingRef: HeadingRef; onNext: () => void }) {
  return (
    <>
      <div aria-hidden className="mb-10">
        <BuildCard
          name="2019 Honda Civic Si"
          mileage={48210}
          reminders={6}
          spent="$3,480"
          entries={[
            { label: "Oil and filter change", meta: "47,900 mi", kind: "service" },
            { label: "Cold air intake", meta: "$329", kind: "mod" },
            { label: "Front brake pads", meta: "45,120 mi", kind: "service" },
          ]}
        />
      </div>
      <StepHeading headingRef={headingRef} title="Your car's whole history, in one place">
        Log every service and mod as it happens. Revlog keeps the timeline and tells you what&apos;s
        due next.
      </StepHeading>
      <button type="button" onClick={onNext} className="btn btn-primary btn-lg w-full">
        Set up my garage
      </button>
    </>
  );
}

function GoalStep({
  headingRef,
  picked,
  onChange,
  onNext,
}: {
  headingRef: HeadingRef;
  picked: Goal[];
  onChange: (goals: Goal[]) => void;
  onNext: () => void;
}) {
  const toggle = (goal: Goal, on: boolean) =>
    onChange(on ? [...picked, goal] : picked.filter((g) => g !== goal));

  return (
    <>
      <StepHeading headingRef={headingRef} title="What do you want to use Revlog for?">
        Pick as many as you like. We&apos;ll suggest where to start.
      </StepHeading>
      <fieldset>
        <legend className="sr-only">What you want to use Revlog for</legend>
        <ul className="space-y-3">
          {GOAL_OPTIONS.map(({ value, icon: Icon, title, hint }) => {
            const on = picked.includes(value);
            return (
              <li key={value}>
                <label
                  className={`hover-pop flex min-h-16 w-full cursor-pointer items-center gap-4 rounded-xl border bg-panel px-4 py-3 has-[:focus-visible]:outline-2 has-[:focus-visible]:outline-offset-2 has-[:focus-visible]:outline-redline ${
                    on ? "border-redline" : "border-graphite"
                  }`}
                >
                  <input
                    type="checkbox"
                    name="goals"
                    value={value}
                    checked={on}
                    onChange={(e) => toggle(value, e.target.checked)}
                    className="sr-only"
                  />
                  <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-lg bg-graphite">
                    <Icon className="h-5 w-5 text-chalk" aria-hidden />
                  </span>
                  <span className="min-w-0 flex-1">
                    <span className="block font-semibold">{title}</span>
                    <span className="block text-sm text-steel">{hint}</span>
                  </span>
                  <span
                    aria-hidden
                    className={`flex h-6 w-6 shrink-0 items-center justify-center rounded-md border transition-colors duration-150 ${
                      on ? "border-redline bg-redline-fill text-on-accent" : "border-field-edge"
                    }`}
                  >
                    {on && <Check className="h-4 w-4" strokeWidth={3} />}
                  </span>
                </label>
              </li>
            );
          })}
        </ul>
      </fieldset>
      <button type="button" onClick={onNext} className="btn btn-primary btn-lg mt-6 w-full">
        Continue
      </button>
    </>
  );
}

// The same form as adding a car from the garage, minus the photo, which gets
// its own step next. Saving answers with the car instead of leaving the page.
function CarStep({
  headingRef,
  canUpload,
  onSaved,
}: {
  headingRef: HeadingRef;
  canUpload: boolean;
  onSaved: (car: StarterCar) => void;
}) {
  const reported = useRef<string | null>(null);
  const report = useCallback(
    (state: CarState) => {
      if (!state?.car || reported.current === state.car.id) return;
      reported.current = state.car.id;
      onSaved(state.car);
    },
    [onSaved],
  );

  return (
    <>
      <StepHeading headingRef={headingRef} title="Which car is first?">
        You can add the rest of your garage later.
      </StepHeading>
      <div className="-mt-6">
        <VehicleForm
          action={saveStarterCar}
          canUpload={canUpload}
          withPhoto={false}
          submitLabel="Save car"
          pendingLabel="Saving…"
          onResult={report}
        />
      </div>
    </>
  );
}

function PhotoFrame({ car, src }: { car: StarterCar; src: string | null }) {
  const name = `${car.year} ${car.make} ${car.model}`;
  return (
    <div className="overflow-hidden rounded-2xl border border-graphite bg-panel">
      <div className="relative aspect-[4/3] bg-graphite">
        {src ? (
          // Local previews and signed links, so no image optimizer.
          // eslint-disable-next-line @next/next/no-img-element
          <img src={src} alt={`Your ${name}`} className="h-full w-full object-cover" />
        ) : (
          <div className="flex h-full items-center justify-center">
            <Car className="h-14 w-14 text-steel" aria-hidden />
          </div>
        )}
      </div>
      <div className="flex items-end justify-between gap-4 p-5">
        <div className="min-w-0">
          <p className="font-display text-xl leading-tight font-semibold">{name}</p>
          <p className="mt-1 text-sm text-steel">
            {car.reminders > 0
              ? `${car.reminders} service reminders set up`
              : "Ready for its first entry"}
          </p>
        </div>
        <p className="readout shrink-0 text-lg">
          {formatMiles(car.mileage)}
          <span className="ml-1 text-xs font-normal text-steel">mi</span>
        </p>
      </div>
    </div>
  );
}

function PhotoStep({
  headingRef,
  car,
  canUpload,
  onDone,
}: {
  headingRef: HeadingRef;
  car: StarterCar;
  canUpload: boolean;
  onDone: (previewUrl: string | null) => void;
}) {
  const [file, setFile] = useState<File | null>(null);
  const [preview, setPreview] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [saving, startSaving] = useTransition();
  const inputRef = useRef<HTMLInputElement>(null);
  const drop = useFileDrop(inputRef, { disabled: !canUpload || saving });

  async function choose(picked: File | undefined) {
    setError(null);
    if (!picked) return;
    // Crop and rotate first; cancelling keeps whatever was chosen before.
    const [edited] = (await editPhotos([picked], { done: "Use photo" })) ?? [];
    if (!edited) return;
    setFile(edited);
    try {
      // HEIC needs converting before Chrome and Firefox can show it.
      setPreview(URL.createObjectURL(await toBrowserImage(edited)));
    } catch {
      setPreview(null);
    }
  }

  function save() {
    if (!file) return;
    setError(null);
    startSaving(async () => {
      try {
        const data = new FormData();
        data.set("photo", file);
        await withResizedPhoto(data);
        const problem = await saveStarterPhoto(car.id, data);
        if (problem) {
          setError(problem);
          return;
        }
        onDone(preview);
      } catch (err) {
        setError((err as Error).message);
      }
    });
  }

  const pickButton = (label: string, primary: boolean) => (
    <button
      type="button"
      onClick={() => inputRef.current?.click()}
      className={`btn btn-lg w-full ${primary ? "btn-primary" : ""}`}
    >
      <Camera className="h-4 w-4" aria-hidden />
      {label}
    </button>
  );

  return (
    <>
      <StepHeading headingRef={headingRef} title="Add a photo of it">
        It leads your car&apos;s page and the build you share.
      </StepHeading>
      <div
        className={`rounded-lg ${drop.over ? "outline-2 outline-offset-4 outline-dashed outline-redline" : ""}`}
        {...drop.dropProps}
      >
        <PhotoFrame car={car} src={preview} />
      </div>
      <div className="mt-6 space-y-3">
        {!canUpload ? (
          <>
            <ConfirmEmailNote action="add a photo" />
            <button type="button" onClick={() => onDone(null)} className="btn btn-primary btn-lg w-full">
              Continue
            </button>
          </>
        ) : (
          <>
            <input
              ref={inputRef}
              type="file"
              accept={PHOTO_ACCEPT}
              className="sr-only"
              tabIndex={-1}
              aria-hidden
              onChange={(e) => {
                const input = e.currentTarget;
                choose(input.files?.[0]).finally(() => {
                  input.value = "";
                });
              }}
            />
            {file ? (
              <>
                <button
                  type="button"
                  onClick={save}
                  disabled={saving}
                  className="btn btn-primary btn-lg w-full"
                >
                  <Upload className="h-4 w-4" aria-hidden />
                  {saving ? "Uploading…" : "Use this photo"}
                </button>
                {!saving && pickButton("Choose a different photo", false)}
              </>
            ) : (
              pickButton("Choose a photo", true)
            )}
            {error && (
              <p role="alert" className="text-sm text-overdue">
                {error}
              </p>
            )}
            {!saving && (
              <button
                type="button"
                onClick={() => onDone(null)}
                className="nav-link mx-auto flex text-sm text-steel"
              >
                Skip for now
              </button>
            )}
          </>
        )}
      </div>
    </>
  );
}

function BuildStep({
  headingRef,
  car,
  photo,
  onNext,
}: {
  headingRef: HeadingRef;
  car: StarterCar;
  photo: string | null;
  onNext: () => void;
}) {
  return (
    <>
      <StepHeading headingRef={headingRef} title="Your garage is ready">
        {car.reminders > 0
          ? `We set up ${car.reminders} service reminders from the usual schedule for a ${car.make}. Adjust them anytime from the car's reminders.`
          : "Everything you log from here builds this car's timeline."}
      </StepHeading>
      <PhotoFrame car={car} src={photo} />
      <button type="button" onClick={onNext} className="btn btn-primary btn-lg mt-6 w-full">
        Log my first entry
      </button>
    </>
  );
}

type Start = {
  key: "mod" | "service" | "import" | "share";
  title: string;
  hint: string;
  href: string;
};

// What each goal would do first. Picks are read in the order they're listed,
// so sharing leads only when it's the one thing picked: a build reads better
// once something is logged.
const START_ORDER: Record<Goal, Start["key"][]> = {
  maintenance: ["service", "import", "mod"],
  mods: ["mod", "service", "import"],
  spending: ["mod", "service", "import"],
  records: ["import", "service", "mod"],
  share: ["share"],
};

function startOrder(goals: Goal[]): Start["key"][] {
  const picked = GOAL_OPTIONS.map((o) => o.value).filter((g) => goals.includes(g));
  const keys = (picked.length ? picked : ["maintenance" as const]).flatMap((g) => START_ORDER[g]);
  return [...new Set([...keys, ...START_ORDER.maintenance])];
}

function StartStep({
  headingRef,
  car,
  goals,
  canUpload,
}: {
  headingRef: HeadingRef;
  car: StarterCar;
  goals: Goal[];
  canUpload: boolean;
}) {
  const base = `/garage/${car.id}`;
  const options: Record<Start["key"], Start> = {
    mod: {
      key: "mod",
      title: "Log a mod",
      hint: "A part you've put on, and what it cost",
      href: `${base}/mods/new`,
    },
    service: {
      key: "service",
      title: "Log a service",
      hint: "An oil change, brakes, anything done to it",
      href: `${base}/service/new`,
    },
    import: {
      key: "import",
      title: "Bring in past records",
      hint: "From a spreadsheet or a stack of receipts",
      href: `${base}/service/import`,
    },
    share: {
      key: "share",
      title: "Post my build",
      hint: "Share it with the Revlog community",
      href: `/community/new?vehicle=${car.id}&build=1`,
    },
  };
  const [first, ...rest] = startOrder(goals).map((k) => options[k]);

  return (
    <>
      <StepHeading headingRef={headingRef} title="Where do you want to start?">
        {canUpload
          ? "Logging something with a receipt? Both forms can read a photo of it and fill in the details."
          : "Start with whatever's freshest. You can fill in older history anytime."}
      </StepHeading>
      <Link href={first.href} className="btn btn-primary btn-lg w-full">
        {first.title}
      </Link>
      <p className="mt-2 text-center text-sm text-steel">{first.hint}</p>
      <ul className="mt-6 space-y-3">
        {rest.map((o) => (
          <li key={o.key}>
            <Link
              href={o.href}
              className="hover-pop flex min-h-16 items-center gap-4 rounded-xl border border-graphite bg-panel px-4 py-3"
            >
              <span className="min-w-0 flex-1">
                <span className="block">{o.title}</span>
                <span className="block text-sm font-normal text-steel">{o.hint}</span>
              </span>
              <ChevronRight className="h-5 w-5 shrink-0 text-steel" aria-hidden />
            </Link>
          </li>
        ))}
      </ul>
      <Link href={base} className="nav-link mx-auto mt-6 flex w-fit text-sm text-steel">
        Go to my garage
      </Link>
    </>
  );
}
