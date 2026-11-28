// Stands in for a form page while it loads: back link, heading, a few fields
// and the save button, so the form lands without shifting.
export function FormSkeleton({ fields = 4, heading = true }: { fields?: number; heading?: boolean }) {
  return (
    <div aria-busy="true" aria-label="Loading">
      {heading && (
        <>
          <div className="skeleton h-5 w-32" />
          <div className="skeleton mt-4 h-10 w-56" />
        </>
      )}
      <div className="mt-8 space-y-6">
        {Array.from({ length: fields }, (_, i) => (
          <div key={i}>
            <div className="skeleton h-4 w-24" />
            <div className="skeleton mt-2 h-11" />
          </div>
        ))}
      </div>
      <div className="skeleton mt-8 h-11 w-36" />
    </div>
  );
}
