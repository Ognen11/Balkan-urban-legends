# Dancing Lady level

A Serbian town at night with flats, a restaurant, a motel, a liquor store and a hospital. The monster is the [[Dancing Lady]].

## Goals, in order
1. **Find the headlamp** in the restaurant.
2. **Find a sledgehammer**, also in the restaurant.
3. **Break the gramophones:** 6 alone, plus 2 for each extra player (8, 10, 12).
4. **Find the hospital patient list.**
5. **The Last Dance:** photograph her dancing, from a window.
6. **Take the photo to the computer** in motel room 01. This starts the ending.

## Safe places
- She never enters the restaurant or the motel. Resting there slowly raises sanity, up to 65.
- Once the last dance can be photographed, their lamps go out and no building is safe.

## Notes in town
Handwritten notes tell her story and hint at how she behaves (`town_notes.gd`). Ogi plans to rework this story later.

## Where it lives
All in `Models/SerbianDancingLady/`:
- Goals and gramophones: `city_level.gd`
- Safe places: `town_refuges.gd`
- Opening: `chapter_opening.gd`
- Performance: `city_optimizer.gd` runs on load, so props added in the editor are covered too

Related: [[Cutscenes]], [[Items]], [[Hiding]]
