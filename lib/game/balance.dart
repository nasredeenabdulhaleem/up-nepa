/// Every tunable number in the game lives in this file.
///
/// Phase 1 only needs the play area. Speeds, damage, timings and drop rates
/// are added here as the game grows.
library;

/// The fixed play area, in world units. Every device sees exactly this area
/// (letterboxed if needed), so scores are fair.
const double worldWidth = 540;
const double worldHeight = 960;
