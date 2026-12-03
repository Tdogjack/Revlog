import { describe, expect, it } from "vitest";
import { CAR_MAKES, closestModel, findMake, findModel, modelSchedule, POPULAR_MAKES } from "@/lib/car-catalog";
import { choiceFromVin } from "@/app/garage/new/car-picker";

describe("car catalog", () => {
  it.each(CAR_MAKES.map((m) => [m.name, m] as const))("%s lists each model once, under a real family", (_, make) => {
    expect(new Set(make.models).size).toBe(make.models.length);
    const families = make.groups.map((g) => g.family);
    for (const family of [...Object.keys(make.trims ?? {}), ...(make.electric ?? [])]) {
      expect(families).toContain(family);
    }
    for (const key of Object.keys(make.overrides ?? {})) {
      expect([...families, ...make.models]).toContain(key);
    }
  });

  it("lists the most popular US makes first, then the rest, each A to Z", () => {
    const names = CAR_MAKES.map((m) => m.name);
    const aToZ = (list: string[]) => [...list].sort((a, b) => a.localeCompare(b));
    const popular = names.slice(0, POPULAR_MAKES.length);
    const rest = names.slice(POPULAR_MAKES.length);
    expect(popular).toEqual(aToZ(POPULAR_MAKES));
    expect(rest).toEqual(aToZ(rest));
  });

  it("lists exact models and still finds family names saved before", () => {
    const bmw = findMake("BMW")!;
    expect(bmw.models).toContain("M340i xDrive");
    expect(bmw.models).not.toContain("3 Series");
    expect(findModel(bmw, "3 Series")).toBe("3 Series");
    expect(findModel(bmw, "m340i xdrive")).toBe("M340i xDrive");
  });

  it("gives each model its family's schedule, and a trim's own when it has one", () => {
    const bmw = findMake("BMW")!;
    expect(modelSchedule(bmw, "330i").oil).toEqual([10000, 12]);
    expect(modelSchedule(bmw, "M3 Competition").oil).toEqual([7500, 12]);
    expect(modelSchedule(bmw, "X5 M").oil).toEqual([7500, 12]);
    expect(modelSchedule(bmw, "i4 M50").oil).toBeNull();
    expect(modelSchedule(findMake("Dodge")!, "Charger Daytona R/T").oil).toBeNull();
    expect(modelSchedule(findMake("Nissan")!, "GT-R Nismo").oil).toEqual([6000, 12]);
  });

  it("matches a VIN's model and trim to a listed model", () => {
    expect(choiceFromVin("BMW", "X5", "xDrive40i").model).toBe("X5 xDrive40i");
    expect(choiceFromVin("BMW", "3-Series", "330i").model).toBe("330i");
    expect(choiceFromVin("Porsche", "911", "Carrera S").model).toBe("911 Carrera S");
    expect(choiceFromVin("Lexus", "IS 350", "").model).toBe("IS 350");
    expect(choiceFromVin("Chevrolet", "Silverado 1500", "LT").model).toBe("Silverado");
    expect(closestModel(findMake("Honda")!, "Civic EX")).toBe("Civic");
  });
});
