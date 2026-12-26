/// Fixed places of everything in and around the compound, shared by the
/// ground drawing, the models and the mains light. World units; see the
/// world layer for the axes.
library;

// ── The walls ───────────────────────────────────────────────────────────────
const double wallThick = 12;
const double wallHigh = 64;

/// The coping (the cap of the wall) adds this much height.
const double copeHigh = 3;

/// Middle of the metal gate in the far wall, and half its opening.
const double gateX = 270;
const double gateHalf = 51;
const double gatePillarHigh = 80;

// ── The street ──────────────────────────────────────────────────────────────
/// The road runs along the far wall between these lines.
const double roadNear = -50, roadFar = -140;
const double gutterNear = -30, gutterFar = -46;

/// A lane that leaves the street northwards.
const double laneLeft = 418, laneRight = 466;

/// The wooden power pole with the transformer.
const double poleX = 400, poleY = -150, poleHigh = 132;

/// Bottom of the transformer on its pole, and its size (x, y, z).
const double transformerZ = 64;
const double transformerWide = 28, transformerDeep = 18, transformerHigh = 36;

/// The other poles of the street, with the same wires.
const List<double> otherPoles = [-260, 1060];

/// Where the cat sits on the far wall.
const double catX = 384;

/// The kiosk across the street.
const double kioskX = 150, kioskY = -166;

/// The parked car in the neighbour's drive.
const double carX = 648, carY = 640;

// ── Houses ──────────────────────────────────────────────────────────────────
// Each: middle x, y of the face towards the camera, width, depth, wall
// height, roof height, wall colour, roof colour, 1 if a candle burns in a
// window at night, 1 if the ridge runs away from the camera.
const List<List<double>> houses = [
  // Across the street.
  [-470, -178, 190, 120, 46, 22, 0, 0, 0, 0],
  [-235, -182, 170, 110, 44, 20, 1, 1, 1, 1],
  [20, -178, 170, 112, 46, 22, 2, 2, 0, 0],
  [262, -180, 150, 118, 50, 22, 3, 3, 1, 0],
  [560, -178, 170, 110, 46, 20, 1, 0, 0, 1],
  [800, -182, 180, 120, 82, 22, 4, 4, 0, 0],
  [1045, -178, 170, 110, 44, 20, 0, 2, 1, 0],
  // The row behind.
  [-380, -345, 180, 100, 46, 22, 2, 3, 0, 0],
  [-100, -350, 170, 100, 80, 22, 0, 1, 1, 0],
  [150, -345, 170, 100, 46, 20, 4, 0, 0, 1],
  [330, -352, 150, 100, 48, 22, 1, 2, 1, 0],
  [600, -345, 180, 100, 44, 22, 3, 3, 0, 0],
  [900, -350, 170, 100, 48, 20, 2, 1, 0, 1],
  // The neighbours on the left.
  [-235, 420, 210, 130, 48, 24, 3, 0, 1, 0],
  [-340, 800, 170, 110, 44, 20, 0, 2, 0, 1],
  [-430, 110, 160, 110, 46, 22, 4, 1, 0, 0],
  // The neighbours on the right.
  [830, 470, 200, 130, 48, 24, 2, 3, 0, 0],
  [900, 840, 170, 110, 44, 20, 1, 4, 1, 1],
  [960, 150, 170, 110, 46, 22, 0, 0, 0, 0],
];

// ── Trees ───────────────────────────────────────────────────────────────────
/// Mango trees: x, y, radius of the crown, height of the trunk.
const List<List<double>> mangoes = [
  [-78, 255, 46, 52],
  [-300, 615, 52, 56],
  [-140, -305, 44, 60],
  [720, 190, 44, 54],
  [1010, 640, 50, 56],
  [700, -300, 46, 62],
];

/// Palms: x, y, height, lean.
const List<List<double>> palms = [
  [606, 96, 118, 0.10],
  [-150, 770, 104, -0.12],
  [642, 905, 110, 0.08],
  [-560, -200, 120, 0.08],
  [470, -300, 126, -0.07],
  [-520, 330, 108, 0.1],
];

/// Neighbours who come out to cheer when the light returns: x, y, colour,
/// size (1 is a grown-up).
const List<List<double>> neighbours = [
  [14, -147, 0, 1],
  [40, -151, 1, 0.7],
  [250, -149, 2, 1],
  [276, -144, 3, 0.65],
  [572, -146, 4, 1],
  [186, -142, 1, 1],
  [-222, 454, 3, 1],
  [842, 504, 0, 0.8],
];

// ── Mains bulbs ─────────────────────────────────────────────────────────────
// Every bulb that runs on mains power has a number. The lamps listed in
// [lamps] also throw a pool of light on the ground.
const int bulbGateLeft = 0;
const int bulbGateRight = 1;
const int bulbWall = 2; // four of them
const int bulbHome = 6; // two windows of our own house, behind the camera
const int bulbStreet = 8; // three street lamps
const int bulbKiosk = 11;
const int bulbFestoon = 12;
const int festoonPerString = 12;
const int bulbHouse = bulbFestoon + festoonPerString * 2;
const int bulbCount = bulbHouse + 19;

/// Lamps: bulb x, y, z, then the middle x, y and radius of its pool of light.
const List<List<double>> lamps = [
  [212, -6, 86, 214, 44, 150],
  [328, -6, 86, 326, 44, 150],
  [12, 320, 72, 52, 320, 135],
  [12, 720, 72, 52, 720, 135],
  [528, 320, 72, 488, 320, 135],
  [528, 640, 72, 488, 640, 135],
  [180, 1000, 40, 180, 925, 125],
  [360, 1000, 40, 360, 925, 125],
  [428, -148, 119, 422, -110, 170],
  [-232, -148, 119, -238, -110, 170],
  [1088, -148, 119, 1082, -110, 170],
  [150, -146, 25, 150, -134, 95],
];

/// The two strings of coloured bulbs run from the gate pillars to these
/// points on the side walls.
const double festoonEndY = 480, festoonEndZ = 73, festoonSag = 15;
