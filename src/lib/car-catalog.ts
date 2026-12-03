// Makes and models people can pick when adding a car, each with the service
// schedule typical for that make. These are make-level figures gathered from
// owner's manuals, dealers, and service guides: they vary by engine and year,
// so the app calls them typical and points owners at their manual. A model only
// gets its own numbers when it really differs, like an electric or track car.

export type ServiceKey =
  | "oil"
  | "rotation"
  | "brakes"
  | "air-filter"
  | "cabin-filter"
  | "brake-fluid"
  | "coolant"
  | "transmission"
  | "differential"
  | "spark-plugs"
  | "battery"
  | "wipers"
  | "inspection";

// Every X miles or Y months, whichever comes first; null means no limit of that kind.
export type Interval = readonly [miles: number | null, months: number | null];
// Null removes a service that doesn't apply.
export type Schedule = Partial<Record<ServiceKey, Interval | null>>;

export const BASE_SCHEDULE: Record<ServiceKey, Interval> = {
  oil: [7500, 12],
  rotation: [7500, null],
  brakes: [15000, 12],
  "air-filter": [30000, 36],
  "cabin-filter": [20000, 24],
  "brake-fluid": [null, 36],
  coolant: [100000, 120],
  transmission: [60000, null],
  differential: [50000, null],
  "spark-plugs": [100000, null],
  battery: [null, 12],
  wipers: [null, 12],
  inspection: [null, 12],
};

// Applied over the base for electric models, whatever the make: no engine
// services, and regenerative braking is gentle on pads.
const ELECTRIC: Schedule = {
  oil: null,
  "air-filter": null,
  transmission: null,
  differential: null,
  "spark-plugs": null,
  rotation: [6250, null],
  brakes: [25000, 24],
  "cabin-filter": [null, 24],
  "brake-fluid": [null, 48],
  coolant: [150000, 120],
};

const GM: Schedule = {
  "brake-fluid": [null, 60],
  coolant: [150000, 60],
  "spark-plugs": [97500, null],
};
const STELLANTIS_US: Schedule = { oil: [10000, 12], rotation: [10000, null] };
const VW_GROUP: Schedule = {
  oil: [10000, 12],
  rotation: [10000, null],
  "brake-fluid": [null, 24],
  "spark-plugs": [40000, null],
};
const GERMAN_PREMIUM: Schedule = {
  oil: [10000, 12],
  rotation: [10000, null],
  "brake-fluid": [null, 24],
  "spark-plugs": [60000, null],
};
// European brands quote long service gaps, commonly around 20,000 km.
const EUROPEAN: Schedule = {
  oil: [12500, 12],
  rotation: [10000, null],
  "brake-fluid": [null, 24],
  "spark-plugs": [60000, null],
};
const ASIAN_VALUE: Schedule = { oil: [6000, 6], rotation: [6000, null], "spark-plugs": [60000, null] };
const CHINESE: Schedule = { oil: [6000, 6], rotation: [6000, null], "spark-plugs": [40000, null] };
const EXOTIC: Schedule = {
  oil: [10000, 12],
  rotation: [10000, null],
  "brake-fluid": [null, 24],
  "spark-plugs": [30000, null],
};
const ELECTRIC_ONLY: Schedule = {};

type CatalogMake = {
  name: string;
  schedule: Schedule;
  // Model families, like "3 Series".
  models: string[];
  // The exact models people pick inside a family, like "330i" or "M340i xDrive".
  // A family with trims is listed by its trims instead of its own name.
  trims?: Record<string, string[]>;
  // Families listed with the other models, and given the electric schedule.
  electric?: string[];
  // A make that only builds electric cars.
  allElectric?: boolean;
  // Families or trims whose numbers really differ from the rest of the make.
  overrides?: Record<string, Schedule>;
};

export type CarMake = CatalogMake & {
  // What the pickers list: each family's trims, or the family itself.
  models: string[];
  // Each family, with the models listed under it, for grouped pickers.
  groups: { family: string; models: string[] }[];
  // Which family a listed trim belongs to.
  familyOf: Record<string, string>;
};

// BMW's M cars want oil more often than the rest of the range.
const M_OIL: Schedule = { oil: [7500, 12] };

const TOYOTA: Schedule = {
  oil: [10000, 12],
  rotation: [5000, 6],
  "spark-plugs": [120000, null],
};
const HONDA: Schedule = { coolant: [120000, 120], "spark-plugs": [105000, null] };
const NISSAN: Schedule = {
  oil: [5000, 6],
  rotation: [5000, 6],
  "spark-plugs": [105000, null],
  coolant: [105000, 120],
};
const HYUNDAI: Schedule = { "spark-plugs": [97500, null], coolant: [120000, 120] };
const FORD: Schedule = { coolant: [100000, 72] };
const JLR: Schedule = {
  oil: [12500, 12],
  rotation: [12500, null],
  "brake-fluid": [null, 24],
  "spark-plugs": [60000, null],
};

const CATALOG: CatalogMake[] = [
  {
    name: "Acura",
    trims: {
      Integra: ["Integra", "Integra Type S", "Integra Type R"],
      MDX: ["MDX", "MDX Type S", "MDX Sport Hybrid"],
      RSX: ["RSX", "RSX Type-S"],
      TL: ["TL", "TL Type-S", "TL SH-AWD"],
      TLX: ["TLX", "TLX Type S"],
    },
    schedule: HONDA,
    models: ["ILX", "Integra", "MDX", "NSX", "RDX", "RL", "RLX", "RSX", "TL", "TLX", "TSX", "ZDX"],
    electric: ["ZDX"],
  },
  {
    name: "Alfa Romeo",
    trims: {
      Giulia: ["Giulia", "Giulia Ti", "Giulia Veloce", "Giulia Quadrifoglio"],
      Stelvio: ["Stelvio", "Stelvio Ti", "Stelvio Veloce", "Stelvio Quadrifoglio"],
      Tonale: ["Tonale", "Tonale Plug-In Hybrid"],
    },
    schedule: EUROPEAN,
    models: ["4C", "Giulia", "Giulietta", "Junior", "MiTo", "Stelvio", "Tonale"],
  },
  {
    name: "Aston Martin",
    trims: {
      DB11: ["DB11 V8", "DB11 V12", "DB11 AMR"],
      DBS: ["DBS", "DBS Superleggera", "DBS 770 Ultimate"],
      DBX: ["DBX", "DBX707"],
      Vantage: ["V8 Vantage", "V12 Vantage", "Vantage"],
    },
    schedule: EXOTIC,
    models: ["DB11", "DB12", "DB9", "DBS", "DBX", "Vanquish", "Vantage"],
  },
  {
    name: "Audi",
    trims: {
      A3: ["A3", "A3 quattro", "A3 Sportback e-tron"],
      A4: ["A4 1.8T", "A4 2.0T", "A4 3.0", "A4 3.2", "A4 40 TFSI", "A4 45 TFSI", "A4 allroad"],
      A5: ["A5 Coupe", "A5 Sportback", "A5 Cabriolet"],
      A6: ["A6 2.0T", "A6 3.0T", "A6 3.2", "A6 4.2", "A6 45 TFSI", "A6 55 TFSI", "A6 allroad"],
      A8: ["A8", "A8 L", "A8 L W12"],
      "e-tron GT": ["e-tron GT", "S e-tron GT", "RS e-tron GT"],
      "Q4 e-tron": ["Q4 40 e-tron", "Q4 50 e-tron quattro", "Q4 Sportback e-tron"],
      "Q6 e-tron": ["Q6 e-tron", "SQ6 e-tron"],
      Q5: ["Q5", "Q5 Sportback", "Q5 hybrid", "Q5 55 TFSI e"],
      Q7: ["Q7", "SQ7"],
      Q8: ["Q8", "SQ8", "RS Q8"],
      R8: ["R8 V8", "R8 V10", "R8 V10 plus", "R8 V10 performance", "R8 GT"],
      TT: ["TT", "TTS", "TT RS"],
    },
    schedule: VW_GROUP,
    models: [
      "A3", "A4", "A5", "A6", "A7", "A8", "e-tron", "e-tron GT", "Q3", "Q4 e-tron", "Q5", "Q6 e-tron",
      "Q7", "Q8", "R8", "RS3", "RS5", "RS6", "RS7", "S3", "S4", "S5", "S6", "SQ5", "TT",
    ],
    electric: ["e-tron", "e-tron GT", "Q4 e-tron", "Q6 e-tron"],
  },
  {
    name: "Bentley",
    trims: {
      Bentayga: ["Bentayga", "Bentayga V8", "Bentayga Speed", "Bentayga Hybrid", "Bentayga EWB"],
      "Continental GT": [
        "Continental GT", "Continental GT V8", "Continental GT Speed", "Continental GTC", "Continental Supersports",
      ],
      "Flying Spur": ["Flying Spur", "Flying Spur V8", "Flying Spur Speed", "Flying Spur Hybrid"],
    },
    schedule: EXOTIC,
    models: ["Bentayga", "Continental GT", "Flying Spur", "Mulsanne"],
  },
  {
    name: "BMW",
    schedule: GERMAN_PREMIUM,
    models: [
      "1 Series", "2 Series", "3 Series", "4 Series", "5 Series", "6 Series", "7 Series", "8 Series",
      "i3", "i4", "i5", "i7", "i8", "iX", "iX1", "iX2", "iX3", "M2", "M3", "M4", "M5", "M6", "M8",
      "X1", "X2", "X3", "X4", "X5", "X6", "X7", "XM", "Z3", "Z4", "Z8",
    ],
    trims: {
      "1 Series": [
        "116i", "118i", "118d", "120i", "120d", "123d", "125i", "128i", "128ti", "130i", "135i", "135is",
        "M135i", "M135i xDrive", "1 Series M Coupe",
      ],
      "2 Series": [
        "218i", "220i", "220d", "228i", "228i xDrive", "228i Gran Coupe", "228i xDrive Gran Coupe", "230i",
        "230i xDrive", "M235i", "M235i xDrive", "M235i xDrive Gran Coupe", "M240i", "M240i xDrive",
        "218i Active Tourer", "220i Active Tourer", "225e Active Tourer",
      ],
      "3 Series": [
        "316i", "318i", "318is", "318ti", "318d", "320i", "320i xDrive", "320d", "323i", "323Ci", "325i",
        "325is", "325Ci", "325xi", "325e", "328i", "328i xDrive", "328xi", "328d", "328d xDrive",
        "328i Gran Turismo", "330i", "330i xDrive", "330Ci", "330xi", "330d", "330e", "330e xDrive",
        "330i Gran Turismo", "335i", "335i xDrive", "335is", "335xi", "335d", "335i Gran Turismo",
        "340i", "340i xDrive", "340i Gran Turismo", "M340i", "M340i xDrive", "M340d xDrive",
        "ActiveHybrid 3",
      ],
      "4 Series": [
        "420i", "420d", "428i", "428i xDrive", "428i Gran Coupe", "430i", "430i xDrive", "430i Gran Coupe",
        "430d", "435i", "435i xDrive", "435i Gran Coupe", "440i", "440i xDrive", "440i Gran Coupe",
        "M440i", "M440i xDrive", "M440i xDrive Gran Coupe",
      ],
      "5 Series": [
        "520i", "520d", "523i", "525i", "525xi", "528i", "528i xDrive", "528xi", "530i", "530i xDrive",
        "530xi", "530d", "530e", "530e xDrive", "535i", "535i xDrive", "535xi", "535d", "535d xDrive",
        "535i Gran Turismo", "540i", "540i xDrive", "540d xDrive", "545i", "550i", "550i xDrive",
        "550i Gran Turismo", "M550i xDrive", "M550d xDrive", "ActiveHybrid 5",
      ],
      "6 Series": [
        "630i", "630d", "633CSi", "635CSi", "640i", "640i xDrive", "640i Gran Coupe", "640i xDrive Gran Coupe",
        "640i Gran Turismo", "640i xDrive Gran Turismo", "645Ci", "650i", "650i xDrive", "650i Gran Coupe",
        "650i xDrive Gran Coupe",
      ],
      "7 Series": [
        "730i", "730d", "735i", "740i", "740i xDrive", "740iL", "740Li", "740Li xDrive", "740e xDrive",
        "740Le xDrive", "740d xDrive", "745i", "745Li", "745e xDrive", "750i", "750i xDrive", "750iL",
        "750Li", "750Li xDrive", "750e xDrive", "760i", "760Li", "760i xDrive", "M760i xDrive",
        "M760e xDrive", "ActiveHybrid 7",
      ],
      "8 Series": [
        "840i", "840i xDrive", "840Ci", "840i Gran Coupe", "840i xDrive Gran Coupe", "850i", "850Ci", "850CSi",
        "M850i xDrive", "M850i xDrive Gran Coupe",
      ],
      i3: ["i3", "i3 REx", "i3s", "i3s REx"],
      i4: ["i4 eDrive35", "i4 eDrive40", "i4 xDrive40", "i4 M50", "i4 M60"],
      i5: ["i5 eDrive40", "i5 xDrive40", "i5 M60 xDrive"],
      i7: ["i7 eDrive50", "i7 xDrive60", "i7 M70 xDrive"],
      i8: ["i8", "i8 Roadster"],
      iX: ["iX xDrive40", "iX xDrive45", "iX xDrive50", "iX xDrive60", "iX M60", "iX M70"],
      iX1: ["iX1 eDrive20", "iX1 xDrive30"],
      iX2: ["iX2 eDrive20", "iX2 xDrive30"],
      iX3: ["iX3", "iX3 50 xDrive"],
      M2: ["M2", "M2 Competition", "M2 CS"],
      M3: ["M3", "M3 Competition", "M3 Competition xDrive", "M3 CS", "M3 CSL", "M3 Touring"],
      M4: ["M4", "M4 Competition", "M4 Competition xDrive", "M4 CS", "M4 CSL", "M4 GTS"],
      M5: ["M5", "M5 Competition", "M5 CS", "M5 Touring"],
      M6: ["M6", "M6 Gran Coupe"],
      M8: ["M8", "M8 Competition", "M8 Competition Gran Coupe"],
      X1: [
        "X1 sDrive18i", "X1 sDrive20i", "X1 sDrive28i", "X1 xDrive25i", "X1 xDrive28i", "X1 xDrive35i",
        "X1 xDrive25e", "X1 M35i",
      ],
      X2: ["X2 sDrive28i", "X2 xDrive28i", "X2 M35i"],
      X3: [
        "X3 2.5i", "X3 3.0i", "X3 3.0si", "X3 xDrive20d", "X3 xDrive28i", "X3 xDrive28d", "X3 xDrive35i",
        "X3 sDrive28i", "X3 sDrive30i", "X3 xDrive30i", "X3 xDrive30e", "X3 30 xDrive", "X3 M40i",
        "X3 M50 xDrive", "X3 M", "X3 M Competition",
      ],
      X4: ["X4 xDrive28i", "X4 xDrive35i", "X4 xDrive30i", "X4 M40i", "X4 M", "X4 M Competition"],
      X5: [
        "X5 3.0i", "X5 4.4i", "X5 4.6is", "X5 4.8i", "X5 4.8is", "X5 xDrive30i", "X5 xDrive35i",
        "X5 sDrive35i", "X5 xDrive35d", "X5 sDrive40i", "X5 xDrive40i", "X5 xDrive40e", "X5 xDrive45e",
        "X5 xDrive48i", "X5 xDrive50i", "X5 xDrive50e", "X5 M50i", "X5 M50d", "X5 M60i", "X5 M",
        "X5 M Competition",
      ],
      X6: [
        "X6 sDrive35i", "X6 xDrive35i", "X6 sDrive40i", "X6 xDrive40i", "X6 xDrive50i", "X6 M50i",
        "X6 M60i", "ActiveHybrid X6", "X6 M", "X6 M Competition",
      ],
      X7: ["X7 xDrive40i", "X7 xDrive50i", "X7 M50i", "X7 M60i", "Alpina XB7"],
      XM: ["XM", "XM Label", "XM Label Red"],
      Z3: ["Z3 1.9", "Z3 2.3", "Z3 2.5i", "Z3 2.8", "Z3 3.0i", "Z3 M Roadster", "Z3 M Coupe"],
      Z4: [
        "Z4 2.5i", "Z4 3.0i", "Z4 3.0si", "Z4 sDrive20i", "Z4 sDrive28i", "Z4 sDrive30i", "Z4 sDrive35i",
        "Z4 sDrive35is", "Z4 M40i", "Z4 M Roadster", "Z4 M Coupe",
      ],
      Z8: ["Z8"],
    },
    electric: ["i3", "i4", "i5", "i7", "iX", "iX1", "iX2", "iX3"],
    overrides: {
      M2: M_OIL,
      M3: M_OIL,
      M4: M_OIL,
      M5: M_OIL,
      M6: M_OIL,
      M8: M_OIL,
      "1 Series M Coupe": M_OIL,
      "X3 M": M_OIL,
      "X3 M Competition": M_OIL,
      "X4 M": M_OIL,
      "X4 M Competition": M_OIL,
      "X5 M": M_OIL,
      "X5 M Competition": M_OIL,
      "X6 M": M_OIL,
      "X6 M Competition": M_OIL,
      "Z3 M Roadster": M_OIL,
      "Z3 M Coupe": M_OIL,
      "Z4 M Roadster": M_OIL,
      "Z4 M Coupe": M_OIL,
    },
  },
  {
    name: "Buick",
    trims: { Regal: ["Regal", "Regal GS", "Regal TourX", "Regal Grand National"] },
    schedule: GM,
    models: ["Enclave", "Encore", "Encore GX", "Envision", "Envista", "LaCrosse", "LeSabre", "Lucerne", "Regal", "Verano"],
  },
  {
    name: "BYD",
    schedule: CHINESE,
    models: ["Atto 3", "Dolphin", "Han", "Qin", "Seal", "Seagull", "Song", "Tang", "Yuan Plus"],
    electric: ["Atto 3", "Dolphin", "Han", "Seal", "Seagull", "Yuan Plus"],
  },
  {
    name: "Cadillac",
    schedule: GM,
    models: [
      "ATS", "CT4", "CT5", "CT6", "CTS", "DTS", "Escalade", "Escalade IQ", "Lyriq", "Optiq", "SRX", "STS",
      "Vistiq", "XT4", "XT5", "XT6", "XTS",
    ],
    trims: {
      ATS: ["ATS", "ATS-V"],
      CT4: ["CT4", "CT4-V", "CT4-V Blackwing"],
      CT5: ["CT5", "CT5-V", "CT5-V Blackwing"],
      CTS: ["CTS", "CTS-V"],
      Escalade: ["Escalade", "Escalade ESV", "Escalade EXT", "Escalade-V"],
      "Escalade IQ": ["Escalade IQ", "Escalade IQL"],
      Lyriq: ["Lyriq", "Lyriq-V"],
      STS: ["STS", "STS-V"],
    },
    electric: ["Escalade IQ", "Lyriq", "Optiq", "Vistiq"],
  },
  {
    name: "Chery",
    schedule: CHINESE,
    models: ["Arrizo 5", "Omoda 5", "Tiggo 4", "Tiggo 7", "Tiggo 8"],
  },
  {
    name: "Chevrolet",
    schedule: GM,
    models: [
      "Astro", "Avalanche", "Aveo", "Blazer", "Blazer EV", "Bolt EUV", "Bolt EV", "Camaro", "Captiva",
      "Cavalier", "Cobalt", "Colorado", "Corvette", "Cruze", "Equinox", "Equinox EV", "Express",
      "HHR", "Impala", "Malibu", "Monte Carlo", "S-10", "Silverado", "Silverado EV", "Sonic", "Spark",
      "Suburban", "Tahoe", "Tracker", "TrailBlazer", "Traverse", "Trax", "Volt",
    ],
    trims: {
      Camaro: ["Camaro", "Camaro RS", "Camaro SS", "Camaro Z28", "Camaro ZL1"],
      Cobalt: ["Cobalt", "Cobalt SS"],
      Colorado: ["Colorado", "Colorado ZR2"],
      Corvette: [
        "Corvette", "Corvette Stingray", "Corvette Grand Sport", "Corvette Z06", "Corvette ZR1", "Corvette ZR1X",
        "Corvette E-Ray",
      ],
      HHR: ["HHR", "HHR SS"],
      Impala: ["Impala", "Impala SS"],
      "Monte Carlo": ["Monte Carlo", "Monte Carlo SS"],
      TrailBlazer: ["TrailBlazer", "TrailBlazer SS"],
    },
    electric: ["Blazer EV", "Bolt EUV", "Bolt EV", "Equinox EV", "Silverado EV"],
  },
  {
    name: "Chrysler",
    schedule: STELLANTIS_US,
    models: ["200", "300", "Pacifica", "PT Cruiser", "Sebring", "Town & Country", "Voyager"],
    trims: {
      "300": ["300", "300C", "300S", "300 SRT8"],
      Pacifica: ["Pacifica", "Pacifica Hybrid"],
    },
  },
  {
    name: "Citroen",
    schedule: EUROPEAN,
    models: ["Berlingo", "C1", "C3", "C3 Aircross", "C4", "C5", "C5 Aircross", "e-C3", "e-C4"],
    electric: ["e-C3", "e-C4"],
  },
  {
    name: "Cupra",
    schedule: VW_GROUP,
    models: ["Ateca", "Born", "Formentor", "Leon", "Tavascan"],
    electric: ["Born", "Tavascan"],
  },
  {
    name: "Dacia",
    schedule: EUROPEAN,
    models: ["Bigster", "Duster", "Jogger", "Logan", "Sandero", "Spring"],
    electric: ["Spring"],
  },
  {
    name: "Daihatsu",
    schedule: ASIAN_VALUE,
    models: ["Ayla", "Copen", "Mira", "Move", "Rocky", "Sirion", "Tanto", "Terios", "Xenia"],
  },
  {
    name: "Dodge",
    schedule: STELLANTIS_US,
    models: [
      "Avenger", "Caliber", "Challenger", "Charger", "Charger Daytona", "Dakota", "Dart", "Durango",
      "Grand Caravan", "Hornet", "Journey", "Magnum", "Neon", "Nitro", "Viper",
    ],
    trims: {
      Caliber: ["Caliber", "Caliber SRT4"],
      Challenger: [
        "Challenger", "Challenger R/T", "Challenger Scat Pack", "Challenger SRT8", "Challenger SRT 392",
        "Challenger SRT Hellcat", "Challenger SRT Hellcat Redeye", "Challenger SRT Demon", "Challenger SRT Demon 170",
      ],
      Charger: [
        "Charger", "Charger R/T", "Charger Scat Pack", "Charger SRT8", "Charger SRT 392", "Charger SRT Hellcat",
        "Charger SRT Hellcat Redeye", "Charger Sixpack",
      ],
      "Charger Daytona": ["Charger Daytona R/T", "Charger Daytona Scat Pack"],
      Durango: ["Durango", "Durango R/T", "Durango SRT", "Durango SRT 392", "Durango SRT Hellcat"],
      Hornet: ["Hornet", "Hornet R/T"],
      Magnum: ["Magnum", "Magnum R/T", "Magnum SRT8"],
      Neon: ["Neon", "Neon SRT-4"],
      Viper: ["Viper", "Viper SRT-10", "Viper GTS", "Viper ACR"],
    },
    electric: ["Charger Daytona"],
    overrides: { Viper: { oil: [6000, 6] } },
  },
  {
    name: "Ferrari",
    schedule: EXOTIC,
    models: ["296", "458", "488", "812", "California", "F8", "Portofino", "Purosangue", "Roma", "SF90"],
    trims: {
      "296": ["296 GTB", "296 GTS"],
      "458": ["458 Italia", "458 Spider", "458 Speciale"],
      "488": ["488 GTB", "488 Spider", "488 Pista"],
      "812": ["812 Superfast", "812 GTS", "812 Competizione"],
      California: ["California", "California T"],
      F8: ["F8 Tributo", "F8 Spider"],
      Portofino: ["Portofino", "Portofino M"],
      Roma: ["Roma", "Roma Spider"],
      SF90: ["SF90 Stradale", "SF90 Spider", "SF90 XX"],
    },
  },
  {
    name: "Fiat",
    schedule: EUROPEAN,
    models: ["124 Spider", "500", "500e", "500L", "500X", "Doblo", "Panda", "Punto", "Tipo"],
    trims: {
      "124 Spider": ["124 Spider", "124 Spider Abarth"],
      "500": ["500", "500 Abarth"],
    },
    electric: ["500e"],
  },
  {
    name: "Ford",
    schedule: FORD,
    models: [
      "Bronco", "Bronco Sport", "C-Max", "Crown Victoria", "E-Transit", "EcoSport", "Edge", "Escape",
      "Escort", "Everest", "Excursion", "Expedition", "Explorer", "F-150", "F-150 Lightning", "F-250",
      "F-350", "Fiesta", "Flex", "Focus", "Fusion", "Galaxy", "Kuga", "Maverick", "Mondeo", "Mustang",
      "Mustang Mach-E", "Puma", "Ranger", "Taurus", "Transit", "Transit Connect",
    ],
    trims: {
      Bronco: ["Bronco", "Bronco Raptor"],
      Edge: ["Edge", "Edge ST"],
      Explorer: ["Explorer", "Explorer ST"],
      "F-150": ["F-150", "F-150 Tremor", "F-150 Raptor", "F-150 Raptor R"],
      Fiesta: ["Fiesta", "Fiesta ST"],
      Focus: ["Focus", "Focus ST", "Focus RS"],
      Fusion: ["Fusion", "Fusion Sport", "Fusion Hybrid", "Fusion Energi"],
      Mustang: [
        "Mustang", "Mustang EcoBoost", "Mustang V6", "Mustang GT", "Mustang Mach 1", "Mustang Bullitt",
        "Mustang Dark Horse", "Mustang SVT Cobra", "Shelby GT350", "Shelby GT350R", "Shelby GT500",
      ],
      "Mustang Mach-E": ["Mustang Mach-E", "Mustang Mach-E GT"],
      Puma: ["Puma", "Puma ST"],
      Ranger: ["Ranger", "Ranger Raptor"],
      Taurus: ["Taurus", "Taurus SHO"],
    },
    electric: ["E-Transit", "F-150 Lightning", "Mustang Mach-E"],
  },
  {
    name: "Geely",
    schedule: CHINESE,
    models: ["Coolray", "Emgrand", "Geometry C", "Monjaro", "Okavango"],
    electric: ["Geometry C"],
  },
  {
    name: "Genesis",
    schedule: HYUNDAI,
    models: ["Electrified G80", "Electrified GV70", "G70", "G80", "G90", "GV60", "GV70", "GV80"],
    trims: {
      G70: ["G70 2.0T", "G70 2.5T", "G70 3.3T"],
      G80: ["G80 2.5T", "G80 3.3T", "G80 3.5T", "G80 3.8", "G80 5.0"],
      G90: ["G90 3.3T", "G90 3.5T", "G90 5.0"],
      GV60: ["GV60", "GV60 Performance"],
      GV70: ["GV70 2.5T", "GV70 3.5T"],
      GV80: ["GV80 2.5T", "GV80 3.5T", "GV80 Coupe"],
    },
    electric: ["Electrified G80", "Electrified GV70", "GV60"],
  },
  {
    name: "GMC",
    schedule: GM,
    models: ["Acadia", "Canyon", "Envoy", "Hummer EV", "Savana", "Sierra", "Sierra EV", "Terrain", "Yukon"],
    trims: {
      Canyon: ["Canyon", "Canyon AT4X"],
      "Hummer EV": ["Hummer EV Pickup", "Hummer EV SUV"],
      Sierra: ["Sierra", "Sierra 1500", "Sierra 2500HD", "Sierra 3500HD"],
      Yukon: ["Yukon", "Yukon XL"],
    },
    electric: ["Hummer EV", "Sierra EV"],
  },
  {
    name: "Great Wall",
    schedule: CHINESE,
    models: ["Haval H6", "Haval Jolion", "Ora Good Cat", "Tank 300", "Wingle"],
    electric: ["Ora Good Cat"],
  },
  {
    name: "Holden",
    schedule: GM,
    models: ["Astra", "Barina", "Captiva", "Colorado", "Commodore", "Cruze", "Trax"],
    trims: { Commodore: ["Commodore", "Commodore SS", "Commodore SS-V"] },
  },
  {
    name: "Honda",
    schedule: HONDA,
    models: [
      "Accord", "City", "Civic", "Clarity", "CR-V", "CR-Z", "Crosstour", "Element", "Fit", "HR-V",
      "Insight", "Jazz", "Odyssey", "Passport", "Pilot", "Prelude", "Prologue", "Ridgeline", "S2000",
    ],
    trims: {
      Accord: ["Accord", "Accord Hybrid"],
      Civic: ["Civic", "Civic Si", "Civic Type R", "Civic Hybrid"],
      "CR-V": ["CR-V", "CR-V Hybrid"],
    },
    electric: ["Prologue"],
  },
  {
    name: "Hummer",
    schedule: GM,
    models: ["H1", "H2", "H3"],
  },
  {
    name: "Hyundai",
    schedule: HYUNDAI,
    models: [
      "Accent", "Azera", "Creta", "Elantra", "Entourage", "Equus", "Genesis", "i10", "i20", "i30",
      "Ioniq", "Ioniq 5", "Ioniq 6", "Ioniq 9", "Kona", "Kona Electric", "Nexo", "Palisade", "Santa Cruz",
      "Santa Fe", "Sonata", "Tiburon", "Tucson", "Veloster", "Venue", "Veracruz",
    ],
    trims: {
      Elantra: ["Elantra", "Elantra GT", "Elantra N Line", "Elantra N", "Elantra Hybrid"],
      Genesis: ["Genesis Coupe", "Genesis Sedan"],
      i20: ["i20", "i20 N"],
      i30: ["i30", "i30 N"],
      "Ioniq 5": ["Ioniq 5", "Ioniq 5 N"],
      "Ioniq 6": ["Ioniq 6", "Ioniq 6 N"],
      Kona: ["Kona", "Kona N Line", "Kona N"],
      "Santa Fe": ["Santa Fe", "Santa Fe Hybrid", "Santa Fe Plug-in Hybrid"],
      Sonata: ["Sonata", "Sonata N Line", "Sonata Hybrid"],
      Tucson: ["Tucson", "Tucson Hybrid", "Tucson Plug-in Hybrid"],
      Veloster: ["Veloster", "Veloster Turbo", "Veloster N"],
    },
    electric: ["Ioniq 5", "Ioniq 6", "Ioniq 9", "Kona Electric"],
  },
  {
    name: "Infiniti",
    schedule: NISSAN,
    models: ["EX35", "FX35", "G35", "G37", "I35", "M35", "Q50", "Q60", "Q70", "QX30", "QX50", "QX55", "QX60", "QX70", "QX80"],
  },
  {
    name: "Isuzu",
    schedule: ASIAN_VALUE,
    models: ["Ascender", "D-Max", "MU-X", "Rodeo", "Trooper"],
  },
  {
    name: "Jaguar",
    schedule: JLR,
    models: ["E-Pace", "F-Pace", "F-Type", "I-Pace", "S-Type", "X-Type", "XE", "XF", "XJ", "XK"],
    trims: {
      "F-Pace": ["F-Pace", "F-Pace SVR"],
      "F-Type": ["F-Type", "F-Type S", "F-Type R", "F-Type SVR", "F-Type P300", "F-Type P450", "F-Type R75"],
      XE: ["XE", "XE SV Project 8"],
      XF: ["XF", "XFR", "XFR-S"],
      XJ: ["XJ", "XJ L", "XJR"],
      XK: ["XK", "XKR", "XKR-S"],
    },
    electric: ["I-Pace"],
  },
  {
    name: "Jeep",
    schedule: STELLANTIS_US,
    models: [
      "Cherokee", "Commander", "Compass", "Gladiator", "Grand Cherokee", "Grand Wagoneer", "Liberty",
      "Patriot", "Renegade", "Wagoneer", "Wrangler",
    ],
    trims: {
      "Grand Cherokee": [
        "Grand Cherokee", "Grand Cherokee L", "Grand Cherokee 4xe", "Grand Cherokee SRT8", "Grand Cherokee SRT",
        "Grand Cherokee Trackhawk",
      ],
      Wrangler: ["Wrangler", "Wrangler Unlimited", "Wrangler 4xe", "Wrangler Rubicon 392"],
    },
  },
  {
    name: "KG Mobility",
    schedule: ASIAN_VALUE,
    models: ["Actyon", "Korando", "Musso", "Rexton", "Tivoli", "Torres"],
  },
  {
    name: "Kia",
    schedule: HYUNDAI,
    models: [
      "Amanti", "Borrego", "Cadenza", "Carnival", "Ceed", "Cerato", "EV3", "EV6", "EV9", "Forte", "K4",
      "K5", "K900", "Niro", "Niro EV", "Optima", "Picanto", "Rio", "Rondo", "Sedona", "Seltos", "Sorento",
      "Soul", "Soul EV", "Spectra", "Sportage", "Stinger", "Telluride",
    ],
    trims: {
      EV6: ["EV6", "EV6 GT"],
      EV9: ["EV9", "EV9 GT"],
      Forte: ["Forte", "Forte GT"],
      K5: ["K5", "K5 GT"],
      Niro: ["Niro", "Niro Plug-in Hybrid"],
      Sorento: ["Sorento", "Sorento Hybrid", "Sorento Plug-in Hybrid"],
      Sportage: ["Sportage", "Sportage Hybrid", "Sportage Plug-in Hybrid"],
      Stinger: ["Stinger", "Stinger GT"],
    },
    electric: ["EV3", "EV6", "EV9", "Niro EV", "Soul EV"],
  },
  {
    name: "Lada",
    schedule: { oil: [6000, 12], rotation: [6000, null], "spark-plugs": [30000, null] },
    models: ["Granta", "Niva", "Vesta", "XRay"],
  },
  {
    name: "Lamborghini",
    schedule: EXOTIC,
    models: ["Aventador", "Gallardo", "Huracan", "Murcielago", "Revuelto", "Temerario", "Urus"],
    trims: {
      Aventador: ["Aventador LP 700-4", "Aventador S", "Aventador SVJ", "Aventador Ultimae"],
      Gallardo: ["Gallardo", "Gallardo LP 560-4", "Gallardo LP 550-2", "Gallardo Superleggera"],
      Huracan: [
        "Huracan LP 610-4", "Huracan LP 580-2", "Huracan Performante", "Huracan EVO", "Huracan EVO RWD",
        "Huracan STO", "Huracan Tecnica", "Huracan Sterrato",
      ],
      Murcielago: ["Murcielago", "Murcielago LP 640", "Murcielago LP 670-4 SV"],
      Urus: ["Urus", "Urus S", "Urus Performante", "Urus SE"],
    },
  },
  {
    name: "Lancia",
    schedule: EUROPEAN,
    models: ["Delta", "Musa", "Ypsilon"],
  },
  {
    name: "Land Rover",
    schedule: JLR,
    models: [
      "Defender", "Discovery", "Discovery Sport", "Freelander", "LR2", "LR3", "LR4", "Range Rover",
      "Range Rover Evoque", "Range Rover Sport", "Range Rover Velar",
    ],
    trims: {
      Defender: ["Defender", "Defender 90", "Defender 110", "Defender 130", "Defender OCTA"],
      "Range Rover": ["Range Rover", "Range Rover LWB", "Range Rover PHEV", "Range Rover SV"],
      "Range Rover Sport": [
        "Range Rover Sport", "Range Rover Sport PHEV", "Range Rover Sport SVR", "Range Rover Sport SV",
      ],
    },
  },
  {
    name: "Lexus",
    schedule: TOYOTA,
    models: [
      "CT", "ES", "GS", "GX", "HS", "IS", "LC", "LFA", "LS", "LX", "NX", "RC", "RX", "RZ", "SC", "TX",
      "UX",
    ],
    trims: {
      CT: ["CT 200h"],
      ES: ["ES 250", "ES 300", "ES 300h", "ES 330", "ES 350"],
      GS: ["GS 200t", "GS 300", "GS 350", "GS 400", "GS 430", "GS 450h", "GS 460", "GS F"],
      GX: ["GX 460", "GX 470", "GX 550"],
      HS: ["HS 250h"],
      IS: ["IS 200t", "IS 250", "IS 250C", "IS 300", "IS 300h", "IS 350", "IS 350C", "IS 500", "IS F"],
      LC: ["LC 500", "LC 500h"],
      LS: ["LS 400", "LS 430", "LS 460", "LS 460 L", "LS 500", "LS 500h", "LS 600h L"],
      LX: ["LX 450", "LX 470", "LX 570", "LX 600", "LX 700h"],
      NX: ["NX 200t", "NX 250", "NX 300", "NX 300h", "NX 350", "NX 350h", "NX 450h+"],
      RC: ["RC 200t", "RC 300", "RC 350", "RC F"],
      RX: [
        "RX 300", "RX 330", "RX 350", "RX 350L", "RX 350h", "RX 400h", "RX 450h", "RX 450hL", "RX 450h+",
        "RX 500h",
      ],
      RZ: ["RZ 300e", "RZ 450e"],
      SC: ["SC 300", "SC 400", "SC 430"],
      TX: ["TX 350", "TX 500h", "TX 550h+"],
      UX: ["UX 200", "UX 250h", "UX 300h"],
    },
    electric: ["RZ"],
  },
  {
    name: "Lincoln",
    schedule: FORD,
    models: ["Aviator", "Continental", "Corsair", "MKC", "MKS", "MKT", "MKX", "MKZ", "Nautilus", "Navigator", "Town Car"],
  },
  {
    name: "Lotus",
    schedule: EXOTIC,
    models: ["Eletre", "Elise", "Emeya", "Emira", "Evora", "Exige"],
    trims: {
      Elise: ["Elise", "Elise SC", "Elise Cup 250"],
      Emira: ["Emira", "Emira V6", "Emira i4"],
      Evora: ["Evora", "Evora S", "Evora 400", "Evora GT"],
      Exige: ["Exige", "Exige S", "Exige Cup 430"],
    },
    electric: ["Eletre", "Emeya"],
  },
  {
    name: "Lucid",
    schedule: ELECTRIC_ONLY,
    models: ["Air", "Gravity"],
    trims: {
      Air: ["Air Pure", "Air Touring", "Air Grand Touring", "Air Sapphire"],
      Gravity: ["Gravity Touring", "Gravity Grand Touring"],
    },
    allElectric: true,
  },
  {
    name: "Mahindra",
    schedule: ASIAN_VALUE,
    models: ["Bolero", "Scorpio", "Thar", "XUV300", "XUV700"],
  },
  {
    name: "Maruti Suzuki",
    schedule: ASIAN_VALUE,
    models: ["Alto", "Baleno", "Brezza", "Dzire", "Ertiga", "Swift", "Wagon R"],
  },
  {
    name: "Maserati",
    schedule: EXOTIC,
    models: ["Ghibli", "GranTurismo", "Grecale", "Levante", "MC20", "Quattroporte"],
    trims: {
      Ghibli: ["Ghibli", "Ghibli S", "Ghibli S Q4", "Ghibli Trofeo"],
      GranTurismo: ["GranTurismo", "GranTurismo S", "GranTurismo MC", "GranTurismo Modena", "GranTurismo Trofeo"],
      Grecale: ["Grecale GT", "Grecale Modena", "Grecale Trofeo"],
      Levante: ["Levante", "Levante S", "Levante GTS", "Levante Trofeo"],
      MC20: ["MC20", "MC20 Cielo"],
      Quattroporte: ["Quattroporte", "Quattroporte S", "Quattroporte S Q4", "Quattroporte GTS", "Quattroporte Trofeo"],
    },
  },
  {
    name: "Mazda",
    schedule: { "spark-plugs": [75000, null] },
    models: [
      "CX-3", "CX-30", "CX-5", "CX-50", "CX-7", "CX-70", "CX-9", "CX-90", "Mazda2", "Mazda3", "Mazda5",
      "Mazda6", "MPV", "MX-30", "MX-5 Miata", "RX-7", "RX-8", "Tribute",
    ],
    trims: {
      "CX-5": ["CX-5", "CX-5 Turbo"],
      "CX-50": ["CX-50", "CX-50 Turbo", "CX-50 Hybrid"],
      "CX-90": ["CX-90", "CX-90 Turbo S", "CX-90 PHEV"],
      Mazda3: ["Mazda3", "Mazda3 Turbo", "Mazdaspeed3"],
      Mazda6: ["Mazda6", "Mazda6 Turbo", "Mazdaspeed6"],
      "MX-5 Miata": ["MX-5 Miata", "MX-5 Miata RF"],
    },
    electric: ["MX-30"],
    overrides: { "RX-8": { oil: [5000, 6], "spark-plugs": [30000, null] }, "RX-7": { oil: [5000, 6], "spark-plugs": [30000, null] } },
  },
  {
    name: "McLaren",
    schedule: EXOTIC,
    models: ["540C", "570S", "600LT", "720S", "750S", "765LT", "Artura", "GT", "GTS"],
    trims: {
      "570S": ["570S", "570S Spider", "570GT"],
      "600LT": ["600LT", "600LT Spider"],
      "720S": ["720S", "720S Spider"],
      "750S": ["750S", "750S Spider"],
      "765LT": ["765LT", "765LT Spider"],
      Artura: ["Artura", "Artura Spider"],
    },
  },
  {
    name: "Mercedes-Benz",
    schedule: GERMAN_PREMIUM,
    models: [
      "A-Class", "AMG GT", "B-Class", "C-Class", "CL-Class", "CLA", "CLE", "CLK", "CLS", "E-Class", "EQB",
      "EQE", "EQS", "G-Class", "GL-Class", "GLA", "GLB", "GLC", "GLE", "GLK", "GLS", "M-Class", "Metris",
      "S-Class", "SL", "SLC", "SLK", "SLS AMG", "Sprinter",
    ],
    trims: {
      "A-Class": ["A 220", "A 220 4MATIC", "AMG A 35", "AMG A 45"],
      "AMG GT": [
        "AMG GT", "AMG GT S", "AMG GT C", "AMG GT R", "AMG GT Black Series", "AMG GT 43", "AMG GT 53",
        "AMG GT 55", "AMG GT 63", "AMG GT 63 S E Performance",
      ],
      "B-Class": ["B 200", "B 250"],
      "C-Class": [
        "C 200", "C 230", "C 240", "C 250", "C 280", "C 300", "C 300 4MATIC", "C 320", "C 350", "C 400",
        "C 450 AMG", "AMG C 32", "AMG C 36", "AMG C 43", "AMG C 55", "AMG C 63", "AMG C 63 S",
      ],
      "CL-Class": ["CL 500", "CL 550", "CL 600", "AMG CL 55", "AMG CL 63", "AMG CL 65"],
      CLA: ["CLA 250", "CLA 250 4MATIC", "AMG CLA 35", "AMG CLA 45"],
      CLE: ["CLE 300", "CLE 450", "AMG CLE 53"],
      CLK: ["CLK 320", "CLK 350", "CLK 430", "CLK 500", "CLK 550", "AMG CLK 55", "AMG CLK 63 Black Series"],
      CLS: ["CLS 450", "CLS 500", "CLS 550", "AMG CLS 53", "AMG CLS 55", "AMG CLS 63"],
      "E-Class": [
        "E 250 BlueTEC", "E 300", "E 320", "E 320 CDI", "E 350", "E 350 4MATIC", "E 400", "E 450",
        "E 450 4MATIC", "E 500", "E 550", "AMG E 43", "AMG E 53", "AMG E 55", "AMG E 63", "AMG E 63 S",
      ],
      EQB: ["EQB 250+", "EQB 300", "EQB 350"],
      EQE: ["EQE 300", "EQE 350+", "EQE 350 4MATIC", "EQE 500", "AMG EQE", "EQE 350 SUV", "EQE 500 SUV", "AMG EQE SUV"],
      EQS: ["EQS 450+", "EQS 450 4MATIC", "EQS 580", "AMG EQS", "EQS 450 SUV", "EQS 580 SUV", "Maybach EQS 680 SUV"],
      "G-Class": ["G 500", "G 550", "AMG G 55", "AMG G 63"],
      "GL-Class": ["GL 320 BlueTEC", "GL 350 BlueTEC", "GL 450", "GL 550", "AMG GL 63"],
      GLA: ["GLA 250", "GLA 250 4MATIC", "AMG GLA 35", "AMG GLA 45"],
      GLB: ["GLB 250", "GLB 250 4MATIC", "AMG GLB 35"],
      GLC: [
        "GLC 300", "GLC 300 4MATIC", "GLC 350e", "GLC 300 Coupe", "AMG GLC 43", "AMG GLC 63",
        "AMG GLC 63 S E Performance",
      ],
      GLE: [
        "GLE 300d", "GLE 350", "GLE 350 4MATIC", "GLE 400", "GLE 450", "GLE 450e", "GLE 580", "AMG GLE 43",
        "AMG GLE 53", "AMG GLE 63", "AMG GLE 63 S",
      ],
      GLK: ["GLK 250 BlueTEC", "GLK 350"],
      GLS: ["GLS 450", "GLS 550", "GLS 580", "AMG GLS 63", "Maybach GLS 600"],
      "M-Class": ["ML 320", "ML 350", "ML 350 BlueTEC", "ML 430", "ML 500", "ML 550", "AMG ML 55", "AMG ML 63"],
      "S-Class": [
        "S 430", "S 450", "S 500", "S 550", "S 560", "S 580", "S 580e", "S 600", "AMG S 55", "AMG S 63",
        "AMG S 65", "Maybach S 580", "Maybach S 680",
      ],
      SL: ["SL 400", "SL 450", "SL 500", "SL 550", "SL 600", "AMG SL 43", "AMG SL 55", "AMG SL 63", "AMG SL 65"],
      SLC: ["SLC 300", "AMG SLC 43"],
      SLK: ["SLK 230", "SLK 250", "SLK 280", "SLK 300", "SLK 320", "SLK 350", "AMG SLK 32", "AMG SLK 55"],
      "SLS AMG": ["SLS AMG", "SLS AMG Black Series"],
    },
    electric: ["EQB", "EQE", "EQS"],
  },
  {
    name: "Mercury",
    schedule: FORD,
    models: ["Grand Marquis", "Mariner", "Milan", "Mountaineer", "Sable"],
  },
  {
    name: "MG",
    schedule: CHINESE,
    models: ["3", "4 EV", "5 EV", "Cyberster", "HS", "MG6", "ZS", "ZS EV"],
    electric: ["4 EV", "5 EV", "Cyberster", "ZS EV"],
  },
  {
    name: "MINI",
    schedule: GERMAN_PREMIUM,
    models: ["Clubman", "Convertible", "Cooper", "Cooper Electric", "Countryman", "Countryman Electric", "Hardtop", "Paceman"],
    trims: {
      Clubman: ["Clubman", "Clubman S", "Clubman John Cooper Works"],
      Convertible: ["Convertible", "Convertible S", "Convertible John Cooper Works"],
      Cooper: ["Cooper", "Cooper S", "Cooper John Cooper Works"],
      Countryman: ["Countryman", "Countryman S", "Countryman S ALL4", "Countryman SE ALL4", "Countryman John Cooper Works"],
      Hardtop: ["Hardtop", "Hardtop S", "Hardtop John Cooper Works"],
    },
    electric: ["Cooper Electric", "Countryman Electric"],
  },
  {
    name: "Mitsubishi",
    schedule: { "spark-plugs": [100000, null] },
    models: ["3000GT", "Eclipse", "Eclipse Cross", "Galant", "Lancer", "Mirage", "Outlander", "Outlander Sport", "Pajero", "Triton"],
    trims: {
      "3000GT": ["3000GT", "3000GT VR-4"],
      Eclipse: ["Eclipse", "Eclipse GS-T", "Eclipse GSX", "Eclipse GT"],
      Lancer: ["Lancer", "Lancer Ralliart", "Lancer Evolution"],
      Outlander: ["Outlander", "Outlander PHEV"],
    },
  },
  {
    name: "NIO",
    schedule: ELECTRIC_ONLY,
    models: ["EC6", "EL6", "EL7", "ES6", "ES8", "ET5", "ET7"],
    allElectric: true,
  },
  {
    name: "Nissan",
    schedule: NISSAN,
    models: [
      "350Z", "370Z", "Altima", "Ariya", "Armada", "Cube", "Frontier", "GT-R", "Juke", "Kicks", "Leaf",
      "March", "Maxima", "Micra", "Murano", "Navara", "NV200", "Pathfinder", "Qashqai", "Quest", "Rogue",
      "Sentra", "Titan", "Versa", "X-Trail", "Xterra", "Z",
    ],
    trims: {
      "350Z": ["350Z", "350Z Roadster", "350Z Nismo"],
      "370Z": ["370Z", "370Z Roadster", "370Z Nismo"],
      Altima: ["Altima", "Altima Coupe", "Altima Hybrid"],
      "GT-R": ["GT-R", "GT-R Track Edition", "GT-R Nismo"],
      Juke: ["Juke", "Juke Nismo"],
      Leaf: ["Leaf", "Leaf Plus"],
      Sentra: ["Sentra", "Sentra SE-R", "Sentra SE-R Spec V", "Sentra Nismo"],
      Titan: ["Titan", "Titan XD"],
      Z: ["Z", "Z Nismo"],
    },
    electric: ["Ariya", "Leaf"],
    overrides: { "GT-R": { oil: [6000, 12] } },
  },
  {
    name: "Oldsmobile",
    schedule: GM,
    models: ["Alero", "Aurora", "Bravada", "Cutlass", "Intrigue", "Silhouette"],
  },
  {
    name: "Opel",
    schedule: EUROPEAN,
    models: ["Astra", "Corsa", "Crossland", "Grandland", "Insignia", "Meriva", "Mokka", "Zafira"],
  },
  {
    name: "Perodua",
    schedule: ASIAN_VALUE,
    models: ["Alza", "Ativa", "Aruz", "Axia", "Bezza", "Myvi"],
  },
  {
    name: "Peugeot",
    schedule: EUROPEAN,
    models: ["108", "2008", "208", "3008", "308", "5008", "508", "e-2008", "e-208", "Partner", "Rifter"],
    electric: ["e-2008", "e-208"],
  },
  {
    name: "Plymouth",
    schedule: STELLANTIS_US,
    models: ["Breeze", "Grand Voyager", "Neon", "Prowler", "Voyager"],
  },
  {
    name: "Polestar",
    schedule: ELECTRIC_ONLY,
    models: ["Polestar 2", "Polestar 3", "Polestar 4"],
    allElectric: true,
  },
  {
    name: "Pontiac",
    schedule: GM,
    models: ["Aztek", "Bonneville", "Firebird", "G6", "G8", "Grand Am", "Grand Prix", "GTO", "Solstice", "Sunfire", "Vibe"],
    trims: {
      Firebird: ["Firebird", "Firebird Formula", "Firebird Trans Am", "Firebird Trans Am WS6"],
      G8: ["G8", "G8 GT", "G8 GXP"],
      "Grand Prix": ["Grand Prix", "Grand Prix GTP", "Grand Prix GXP"],
      Solstice: ["Solstice", "Solstice GXP"],
      Vibe: ["Vibe", "Vibe GT"],
    },
  },
  {
    name: "Porsche",
    schedule: { ...GERMAN_PREMIUM, "spark-plugs": [40000, null] },
    models: [
      "718 Boxster", "718 Cayman", "911", "918 Spyder", "Boxster", "Carrera GT", "Cayenne", "Cayman", "Macan",
      "Macan Electric", "Panamera", "Taycan",
    ],
    trims: {
      "718 Boxster": ["718 Boxster", "718 Boxster S", "718 Boxster T", "718 Boxster GTS 4.0", "718 Spyder", "718 Spyder RS"],
      "718 Cayman": ["718 Cayman", "718 Cayman S", "718 Cayman T", "718 Cayman GTS 4.0", "718 Cayman GT4", "718 Cayman GT4 RS"],
      "911": [
        "911 Carrera", "911 Carrera S", "911 Carrera 4", "911 Carrera 4S", "911 Carrera T", "911 Carrera GTS",
        "911 Carrera 4 GTS", "911 Targa 4", "911 Targa 4S", "911 Targa 4 GTS", "911 Turbo", "911 Turbo S",
        "911 GT3", "911 GT3 Touring", "911 GT3 RS", "911 GT2 RS", "911 Dakar", "911 S/T", "911 Sport Classic",
      ],
      Boxster: ["Boxster", "Boxster S", "Boxster GTS", "Boxster Spyder"],
      Cayenne: [
        "Cayenne", "Cayenne S", "Cayenne GTS", "Cayenne Turbo", "Cayenne Turbo S", "Cayenne Turbo GT",
        "Cayenne E-Hybrid", "Cayenne S E-Hybrid", "Cayenne Turbo E-Hybrid", "Cayenne Coupe",
      ],
      Cayman: ["Cayman", "Cayman S", "Cayman R", "Cayman GTS", "Cayman GT4"],
      Macan: ["Macan", "Macan S", "Macan T", "Macan GTS", "Macan Turbo"],
      "Macan Electric": ["Macan 4 Electric", "Macan 4S Electric", "Macan Turbo Electric"],
      Panamera: [
        "Panamera", "Panamera 4", "Panamera 4S", "Panamera GTS", "Panamera Turbo", "Panamera Turbo S",
        "Panamera 4 E-Hybrid", "Panamera Turbo S E-Hybrid", "Panamera Sport Turismo",
      ],
      Taycan: [
        "Taycan", "Taycan 4", "Taycan 4S", "Taycan GTS", "Taycan Turbo", "Taycan Turbo S", "Taycan Turbo GT",
        "Taycan Cross Turismo",
      ],
    },
    electric: ["Macan Electric", "Taycan"],
  },
  {
    name: "Proton",
    schedule: ASIAN_VALUE,
    models: ["Iriz", "Persona", "Saga", "X50", "X70", "X90"],
  },
  {
    name: "Ram",
    schedule: STELLANTIS_US,
    models: ["1500", "2500", "3500", "Dakota", "ProMaster", "ProMaster City"],
    trims: {
      "1500": ["1500", "1500 Classic", "1500 TRX", "1500 RHO"],
      "2500": ["2500", "2500 Power Wagon"],
    },
  },
  {
    name: "Renault",
    schedule: EUROPEAN,
    models: ["5 E-Tech", "Arkana", "Captur", "Clio", "Duster", "Kadjar", "Kangoo", "Koleos", "Megane", "Megane E-Tech", "Scenic", "Twingo", "Zoe"],
    trims: {
      Clio: ["Clio", "Clio RS"],
      Megane: ["Megane", "Megane RS"],
    },
    electric: ["5 E-Tech", "Megane E-Tech", "Zoe"],
  },
  {
    name: "Rivian",
    schedule: ELECTRIC_ONLY,
    models: ["R1S", "R1T", "R2"],
    trims: {
      R1S: ["R1S Dual Motor", "R1S Tri Motor", "R1S Quad Motor"],
      R1T: ["R1T Dual Motor", "R1T Tri Motor", "R1T Quad Motor"],
    },
    allElectric: true,
  },
  {
    name: "Rolls-Royce",
    schedule: EXOTIC,
    models: ["Cullinan", "Dawn", "Ghost", "Phantom", "Spectre", "Wraith"],
    trims: {
      Cullinan: ["Cullinan", "Cullinan Black Badge"],
      Dawn: ["Dawn", "Dawn Black Badge"],
      Ghost: ["Ghost", "Ghost Black Badge"],
      Phantom: ["Phantom", "Phantom Extended"],
      Wraith: ["Wraith", "Wraith Black Badge"],
    },
    electric: ["Spectre"],
  },
  {
    name: "Saab",
    schedule: EUROPEAN,
    models: ["9-2X", "9-3", "9-4X", "9-5", "9-7X"],
    trims: {
      "9-3": ["9-3", "9-3 Aero", "9-3 Viggen"],
      "9-5": ["9-5", "9-5 Aero"],
    },
  },
  {
    name: "Saturn",
    schedule: GM,
    models: ["Aura", "Ion", "Outlook", "Relay", "S-Series", "Sky", "Vue"],
  },
  {
    name: "Scion",
    schedule: TOYOTA,
    models: ["FR-S", "iA", "iM", "iQ", "tC", "xA", "xB", "xD"],
  },
  {
    name: "SEAT",
    schedule: VW_GROUP,
    models: ["Alhambra", "Arona", "Ateca", "Ibiza", "Leon", "Tarraco"],
  },
  {
    name: "Skoda",
    schedule: VW_GROUP,
    models: ["Elroq", "Enyaq", "Fabia", "Kamiq", "Karoq", "Kodiaq", "Octavia", "Rapid", "Scala", "Superb"],
    electric: ["Elroq", "Enyaq"],
  },
  {
    name: "Smart",
    schedule: GERMAN_PREMIUM,
    models: ["#1", "#3", "ForFour", "ForTwo", "ForTwo Electric"],
    electric: ["#1", "#3", "ForTwo Electric"],
  },
  {
    name: "Subaru",
    schedule: {
      oil: [6000, 6],
      rotation: [6000, 6],
      "spark-plugs": [60000, null],
      "brake-fluid": [30000, 36],
      coolant: [137500, 132],
    },
    models: [
      "Ascent", "Baja", "BRZ", "Crosstrek", "Forester", "Impreza", "Legacy", "Outback", "Solterra",
      "SVX", "Tribeca", "WRX", "WRX STI", "XV",
    ],
    trims: {
      BRZ: ["BRZ", "BRZ tS"],
      Crosstrek: ["Crosstrek", "Crosstrek Hybrid", "Crosstrek Wilderness"],
      Forester: ["Forester", "Forester XT", "Forester Wilderness", "Forester Hybrid"],
      Impreza: ["Impreza", "Impreza 2.5RS", "Impreza RS", "Impreza Outback Sport"],
      Legacy: ["Legacy", "Legacy GT", "Legacy Spec.B"],
      Outback: ["Outback", "Outback XT", "Outback Wilderness"],
      WRX: ["WRX", "WRX tS"],
      "WRX STI": ["WRX STI", "WRX STI S209"],
    },
    electric: ["Solterra"],
  },
  {
    name: "Suzuki",
    schedule: ASIAN_VALUE,
    models: ["Forenza", "Grand Vitara", "Ignis", "Jimny", "Kizashi", "SX4", "Swift", "Vitara", "XL-7"],
    trims: { Swift: ["Swift", "Swift Sport"] },
  },
  {
    name: "Tata",
    schedule: ASIAN_VALUE,
    models: ["Altroz", "Harrier", "Nexon", "Nexon EV", "Punch", "Safari", "Tiago", "Tiago EV"],
    electric: ["Nexon EV", "Tiago EV"],
  },
  {
    name: "Tesla",
    schedule: {
      // Tesla's manuals: brake fluid checked every 4 years, rotation at 6,250 mi.
      coolant: null,
    },
    models: ["Cybertruck", "Model 3", "Model S", "Model X", "Model Y", "Roadster"],
    trims: {
      Cybertruck: ["Cybertruck RWD", "Cybertruck AWD", "Cybertruck Cyberbeast"],
      "Model 3": [
        "Model 3 Standard Range", "Model 3 Standard Range Plus", "Model 3 Rear-Wheel Drive", "Model 3 Long Range",
        "Model 3 Performance",
      ],
      "Model S": [
        "Model S 60", "Model S 70", "Model S 75", "Model S 85", "Model S 90D", "Model S 100D", "Model S P85D",
        "Model S P90D", "Model S P100D", "Model S Long Range", "Model S Plaid",
      ],
      "Model X": [
        "Model X 75D", "Model X 90D", "Model X 100D", "Model X P90D", "Model X P100D", "Model X Long Range",
        "Model X Plaid",
      ],
      "Model Y": [
        "Model Y Standard", "Model Y Rear-Wheel Drive", "Model Y Long Range", "Model Y Performance",
      ],
    },
    allElectric: true,
    overrides: {
      "Model S": { "cabin-filter": [null, 36] },
      "Model X": { "cabin-filter": [null, 36] },
    },
  },
  {
    name: "Toyota",
    schedule: TOYOTA,
    models: [
      "4Runner", "86", "Aurion", "Avalon", "Avensis", "Aygo", "bZ4X", "C-HR", "Camry", "Celica", "Corolla",
      "Corolla Cross", "Crown", "Echo", "FJ Cruiser", "Fortuner", "GR Corolla", "GR Supra", "GR86",
      "Grand Highlander", "Highlander", "Hilux", "Land Cruiser", "Matrix", "Mirai", "MR2", "Prius",
      "RAV4", "Sequoia", "Sienna", "Solara", "Supra", "Tacoma", "Tundra", "Venza", "Yaris",
    ],
    trims: {
      "4Runner": ["4Runner", "4Runner TRD Pro"],
      Camry: ["Camry", "Camry Hybrid", "Camry TRD"],
      Celica: ["Celica", "Celica GT-S", "Celica All-Trac"],
      Corolla: ["Corolla", "Corolla Hybrid", "Corolla iM"],
      "GR Supra": ["GR Supra 2.0", "GR Supra 3.0"],
      Highlander: ["Highlander", "Highlander Hybrid"],
      "Land Cruiser": ["Land Cruiser", "Land Cruiser Prado"],
      Prius: ["Prius", "Prius c", "Prius v", "Prius Prime"],
      RAV4: ["RAV4", "RAV4 Hybrid", "RAV4 Prime"],
      Supra: ["Supra", "Supra Turbo"],
      Tacoma: ["Tacoma", "Tacoma Hybrid", "Tacoma TRD Pro"],
      Tundra: ["Tundra", "Tundra Hybrid", "Tundra TRD Pro"],
      Yaris: ["Yaris", "GR Yaris"],
    },
    electric: ["bZ4X"],
    overrides: { "GR Corolla": { oil: [5000, 6] } },
  },
  {
    name: "Vauxhall",
    schedule: EUROPEAN,
    models: ["Astra", "Corsa", "Crossland", "Grandland", "Insignia", "Mokka", "Vivaro", "Zafira"],
  },
  {
    name: "Volkswagen",
    schedule: VW_GROUP,
    models: [
      "Arteon", "Atlas", "Atlas Cross Sport", "Beetle", "CC", "e-Golf", "Eos", "GLI", "Golf", "Golf R",
      "GTI", "ID.3", "ID.4", "ID.Buzz", "Jetta", "Passat", "Phaeton", "Polo", "Rabbit", "Routan", "T-Cross",
      "T-Roc", "Taos", "Tiguan", "Touareg", "Transporter",
    ],
    trims: {
      Beetle: ["Beetle", "Beetle Turbo", "Beetle TDI"],
      Golf: ["Golf", "Golf TDI", "Golf SportWagen", "Golf Alltrack"],
      "ID.4": ["ID.4", "ID.4 AWD", "ID.4 GTX"],
      Jetta: ["Jetta", "Jetta TDI", "Jetta SportWagen"],
      Passat: ["Passat", "Passat TDI", "Passat W8"],
      Polo: ["Polo", "Polo GTI"],
      Touareg: ["Touareg", "Touareg TDI", "Touareg V10 TDI", "Touareg Hybrid"],
    },
    electric: ["e-Golf", "ID.3", "ID.4", "ID.Buzz"],
  },
  {
    name: "Volvo",
    schedule: GERMAN_PREMIUM,
    models: ["C30", "C40", "C70", "EC40", "EX30", "EX40", "EX90", "S40", "S60", "S80", "S90", "V40", "V50", "V60", "V70", "V90", "XC40", "XC60", "XC70", "XC90"],
    trims: {
      C30: ["C30", "C30 T5"],
      S40: ["S40", "S40 T5"],
      S60: ["S60", "S60 T5", "S60 T6", "S60 T8", "S60 B5", "S60 R", "S60 Polestar"],
      S80: ["S80", "S80 T6", "S80 V8"],
      S90: ["S90 T5", "S90 T6", "S90 T8", "S90 B6"],
      V60: ["V60 T5", "V60 T6", "V60 T8", "V60 Cross Country", "V60 Polestar"],
      V70: ["V70", "V70 T5", "V70 R"],
      V90: ["V90 T6", "V90 Cross Country"],
      XC40: ["XC40 T4", "XC40 T5", "XC40 B5"],
      XC60: ["XC60 T5", "XC60 T6", "XC60 T8", "XC60 B5", "XC60 B6"],
      XC90: ["XC90 3.2", "XC90 V8", "XC90 T5", "XC90 T6", "XC90 T8", "XC90 B5", "XC90 B6"],
    },
    electric: ["C40", "EC40", "EX30", "EX40", "EX90"],
  },
  {
    name: "XPeng",
    schedule: ELECTRIC_ONLY,
    models: ["G3", "G6", "G9", "P5", "P7"],
    allElectric: true,
  },
  {
    name: "Zeekr",
    schedule: ELECTRIC_ONLY,
    models: ["001", "009", "7X", "X"],
    allElectric: true,
  },
];

function withTrims(make: CatalogMake): CarMake {
  const groups = make.models.map((family) => ({ family, models: make.trims?.[family] ?? [family] }));
  const familyOf: Record<string, string> = {};
  for (const { family, models } of groups) for (const m of models) familyOf[m] = family;
  return { ...make, models: groups.flatMap((g) => g.models), groups, familyOf };
}

// The best-selling makes in the US. Pickers show these above the rest; both
// groups are in A to Z order.
export const POPULAR_MAKES = [
  "BMW", "Chevrolet", "Dodge", "Ford", "GMC", "Honda", "Hyundai", "Jeep", "Kia", "Lexus", "Mazda",
  "Mercedes-Benz", "Nissan", "Ram", "Subaru", "Tesla", "Toyota", "Volkswagen",
];

export const CAR_MAKES: CarMake[] = CATALOG.map(withTrims).sort(
  (a, b) =>
    Number(!POPULAR_MAKES.includes(a.name)) - Number(!POPULAR_MAKES.includes(b.name)) ||
    a.name.localeCompare(b.name),
);

// "BMW" = "bmw", "3-Series" = "3 Series", so a VIN lookup or a typed name still matches.
function normalize(name: string) {
  return name.toLowerCase().replace(/[^a-z0-9]/g, "");
}

export function findMake(name: string) {
  const key = normalize(name);
  return key ? CAR_MAKES.find((m) => normalize(m.name) === key) : undefined;
}

// A listed model, or a family name saved before its trims were listed ("3 Series").
export function findModel(make: CarMake, name: string) {
  const key = normalize(name);
  if (!key) return undefined;
  return (
    make.models.find((m) => normalize(m) === key) ??
    make.groups.find((g) => normalize(g.family) === key)?.family
  );
}

// VIN lookups often add a body or size: "Silverado 1500" should still find "Silverado".
// Only returns a model the pickers list, never a family that is listed by its trims.
export function closestModel(make: CarMake, name: string) {
  const key = normalize(name);
  if (!key) return undefined;
  return (
    make.models.find((m) => normalize(m) === key) ??
    make.models
      .filter((m) => key.startsWith(normalize(m)))
      .sort((a, b) => normalize(b).length - normalize(a).length)[0]
  );
}

export function modelSchedule(make: CarMake, model: string): Record<ServiceKey, Interval | null> {
  const family = make.familyOf[model] ?? model;
  const electric = make.allElectric || make.electric?.includes(family);
  return {
    ...BASE_SCHEDULE,
    // A make's numbers are for its engines, so its electric models skip them.
    // An all-electric make's own numbers are for electric cars, so they win.
    ...(electric ? ELECTRIC : make.schedule),
    ...(make.allElectric ? make.schedule : {}),
    ...make.overrides?.[family],
    ...make.overrides?.[model],
  };
}
