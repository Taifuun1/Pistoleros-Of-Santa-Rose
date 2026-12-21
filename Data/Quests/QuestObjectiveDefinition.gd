extends Resource
class_name QuestObjectiveDefinition

## Authored quest objective (Docs/System Design/Journal/Quests.md). Immutable at
## runtime: the quest service owns progress and only reads these fields.

@export var objective_id: String = ""
## Shown as the current "Next" objective.
@export_multiline var objective_text: String = ""
## Added to progress history once this objective is completed.
@export_multiline var history_text: String = ""
## Optional stable Location/key-point id in the generated Overworld map.
@export var map_target_id: String = ""
## Objective ids that must all be completed before this objective becomes
## available (Docs/System Design/Journal/Quests.md, dependency model). Empty
## marks an entry objective; authored objective order still drives projection
## and marker order.
## param: Array[String]
@export var prerequisite_objective_ids: Array[String] = []
## Party money granted exactly once when this objective completes (Docs/System
## Design/Bank Robbery Implementation Plan.md, quest rewards). Zero means no
## payout. The grant is part of the completion command and stays blocked while
## the world is Off Trail.
@export var reward_money: int = 0
## Authored item/resource/legendary rewards, granted atomically with
## reward_money inside completeObjective(). Each entry is
## { "kind": "item"|"resource"|"legendary", "definition_id": String, "quantity": int }.
@export var rewards: Array[Dictionary] = []
