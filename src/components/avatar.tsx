// A person's profile picture in a circle, or the first letter of their
// username when they haven't added one. The size comes from `className`;
// `text` sets the letter's size to match.
export function Avatar({
  src,
  name,
  className = "h-7 w-7",
  text = "text-xs",
}: {
  src?: string | null;
  name: string;
  className?: string;
  text?: string;
}) {
  if (src) {
    return (
      // Public Supabase links, already sized on upload.
      // eslint-disable-next-line @next/next/no-img-element
      <img
        src={src}
        alt=""
        decoding="async"
        loading="lazy"
        className={`shrink-0 rounded-full bg-graphite object-cover ${className}`}
      />
    );
  }
  return (
    <span
      aria-hidden
      className={`flex shrink-0 items-center justify-center rounded-full bg-redline-fill font-semibold text-on-accent ${text} ${className}`}
    >
      {name.slice(0, 1).toUpperCase()}
    </span>
  );
}
