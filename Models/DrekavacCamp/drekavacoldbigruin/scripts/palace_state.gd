class_name PalaceState
extends RefCounted
## Persistent flags for the palace ruins. Stored in AdventureInventory.world_flags so they
## travel with the existing checkpoint save/restore.

const PREFIX := "drekavac_palace/"
const BLOOD_ITEM := &"drekavac_blood"
const BLOOD_NAME := "Blood of a Dead Drekavac"
const BLOOD_DESCRIPTION := "A sealed glass vial containing the preserved blood of a deceased Drekavac. The liquid remains unnaturally fresh. The old alchemist believed it contained the creature's final cry, something another Drekavac could still hear."


static func get_flag(key: String, default_value: Variant = false) -> Variant:
	return AdventureInventory.world_flags.get(PREFIX + key, default_value)


static func set_flag(key: String, value: Variant = true) -> void:
	AdventureInventory.world_flags[PREFIX + key] = value


static func save_progress() -> void:
	# Checkpoint retries restore inventory, collected pickups and world flags together.
	AdventureInventory.save_checkpoint()
