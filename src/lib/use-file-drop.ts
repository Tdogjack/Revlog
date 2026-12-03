"use client";

import { useRef, useState, type DragEvent, type RefObject } from "react";

// Whether a file passes an <input accept> list like "image/*,.heic,.pdf".
function accepts(file: File, accept: string) {
  if (!accept) return true;
  const name = file.name.toLowerCase();
  const type = file.type.toLowerCase();
  return accept
    .split(",")
    .map((rule) => rule.trim().toLowerCase())
    .some((rule) => {
      if (!rule) return false;
      if (rule.startsWith(".")) return name.endsWith(rule);
      if (rule.endsWith("/*")) return type.startsWith(rule.slice(0, -1));
      return type === rule;
    });
}

const carriesFiles = (e: DragEvent) => e.dataTransfer.types.includes("Files");

// Lets files be dragged onto an area as if they were picked with its file
// input: the dropped files go into the input and its change handler runs, so
// each form keeps one path for picked and dropped photos. Drags that aren't
// files (like reordering photos) pass straight through.
export function useFileDrop(
  inputRef: RefObject<HTMLInputElement | null>,
  { disabled = false }: { disabled?: boolean } = {},
) {
  const [over, setOver] = useState(false);
  // dragenter and dragleave fire for every child crossed, so count them.
  const depth = useRef(0);

  const dropProps = {
    onDragEnter(e: DragEvent) {
      if (!carriesFiles(e)) return;
      e.preventDefault();
      depth.current += 1;
      if (!disabled) setOver(true);
    },
    onDragOver(e: DragEvent) {
      if (!carriesFiles(e)) return;
      e.preventDefault();
      e.dataTransfer.dropEffect = disabled ? "none" : "copy";
    },
    onDragLeave(e: DragEvent) {
      if (!carriesFiles(e)) return;
      depth.current = Math.max(0, depth.current - 1);
      if (depth.current === 0) setOver(false);
    },
    onDrop(e: DragEvent) {
      if (!carriesFiles(e)) return;
      e.preventDefault();
      depth.current = 0;
      setOver(false);
      const input = inputRef.current;
      if (disabled || !input || input.disabled) return;
      const dropped = [...e.dataTransfer.files].filter((f) => accepts(f, input.accept));
      if (dropped.length === 0) return;
      const files = new DataTransfer();
      for (const f of input.multiple ? dropped : dropped.slice(0, 1)) files.items.add(f);
      input.files = files.files;
      input.dispatchEvent(new Event("change", { bubbles: true }));
    },
  };

  return { over: over && !disabled, dropProps };
}
