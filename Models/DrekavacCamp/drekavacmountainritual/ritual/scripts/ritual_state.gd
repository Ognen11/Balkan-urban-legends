class_name RitualState
extends RefCounted
## Persistent flags for the final chapter (the Last Cry ritual on the mountain).
## Stored in AdventureInventory.world_flags like the palace flags (PalaceState), so they travel with
## the existing checkpoint save/restore and a death retry reloads a consistent encounter.

const PREFIX := "drekavac_ritual/"
const CROSS_ITEM := &"drekavac_cross"
const BLOOD_ITEM := &"drekavac_blood"
## Map markers in DrekavacMountainRitual/MapIntegration read these flags (meta "reveal_flag").
const MAP_REVEAL_FLAGS := [
	"drekavac_mountain/hidden_sanctuary_location_revealed",
	"drekavac_mountain/mountain_location_revealed",
	"drekavac_mountain/shelter_location_revealed",
]

# --- flag keys (all bool unless noted) ---
const CROSS_COLLECTED := "cross_collected"
const BLOOD_COLLECTED := "blood_collected"
const INSTRUCTIONS_READ := "instructions_read"
const SANCTUARY_DISCOVERED := "sanctuary_discovered"
const CROSS_PLACED := "cross_placed"
const BLOOD_POURED := "blood_poured"
const SUMMONED := "drekavac_summoned"
## int: 0 = still across the river, 1 = crossed the log, 2 = climbing the mountain, 3 = reached the sanctuary
const LURE_STAGE := "lure_stage"
## int: how many guardians are awake, in order (0..3)
const PILLARS := "pillar_progress"
const CIRCLE_ACTIVE := "binding_circle_active"
const TRAPPED := "drekavac_trapped"
const DEFEATED := "drekavac_defeated"
const ENDING := "ending_unlocked"
const BRIDGE_ENCOUNTER := "bridge_encounter_done"

const PILLAR_ORDER: Array[StringName] = [&"eye", &"hand", &"heart"]


static func get_flag(key: String, default_value: Variant = false) -> Variant:
	return AdventureInventory.world_flags.get(PREFIX + key, default_value)


static func set_flag(key: String, value: Variant = true) -> void:
	AdventureInventory.world_flags[PREFIX + key] = value


static func save_progress() -> void:
	AdventureInventory.save_checkpoint()


static func has_cross() -> bool:
	return AdventureInventory.find(CROSS_ITEM) >= 0


static func has_blood() -> bool:
	return AdventureInventory.find(BLOOD_ITEM) >= 0


static func blood_taken() -> bool:
	return has_blood() or PalaceState.get_flag("blood_taken") or get_flag(BLOOD_POURED)


static func pillar_progress() -> int:
	return int(get_flag(PILLARS, 0))


static func lure_stage() -> int:
	return int(get_flag(LURE_STAGE, 0))


## The encounter is live from the moment the Last Cry is released until the creature is destroyed.
static func encounter_active() -> bool:
	return bool(get_flag(BLOOD_POURED)) and not bool(get_flag(DEFEATED))


static func defeated() -> bool:
	return bool(get_flag(DEFEATED))


static func reveal_sanctuary_on_map() -> bool:
	var changed := false
	for flag: String in MAP_REVEAL_FLAGS:
		if not AdventureInventory.world_flags.get(flag, false):
			AdventureInventory.world_flags[flag] = true
			changed = true
	return changed
