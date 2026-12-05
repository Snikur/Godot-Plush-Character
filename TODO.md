# TODO: Quest System Redesign (Data-Driven)

## Goal

Replace the scene-attached quest system with a data-driven, extensible quest system featuring a quest log (L key), current quest tracker, server-validated progression, and NPC quest offering with prerequisites.

## Tasks

### 1. Data Layer — Quest Resources

- [x] Create `quest_objective.gd` (Resource): Base class with `type` enum (KILL, COLLECT, VISIT), `target` (ItemResource/NodePath), `required_amount`, `current_amount`, `is_completed`
- [x] Create `quest_reward.gd` (Resource): Base class with `type` enum (GOLD, XP, ITEM), `amount`, and optional `item_resource` reference
- [x] Create `quest_data.gd` (Resource): Quest metadata — `id` (StringName), `title`, `description`, `objectives` (Array[QuestObjective]), `rewards` (Array[QuestReward]), `prerequisites` (Array[StringName]), `repeatable` (bool)
- [x] Create sample `.tres` quest files (e.g., "kill_5_wolves.tres", "collect_3_herbs.tres") to verify editor integration

### 2. Quest Manager — Central State Machine

- [x] Create `quest_manager.gd` (autoload replacement): Manages per-player quest state — `available_quests`, `active_quests`, `completed_quests` (Dictionaries keyed by player ID and quest ID)
- [x] Implement `start_quest(player_id, quest_id)`, `complete_quest(player_id, quest_id)`, `get_quest_state(player_id, quest_id)` methods
- [x] Implement `add_progress(player_id, quest_id, objective_type, amount)` method that updates objective progress and auto-completes objectives/quests when done
- [x] Implement `can_start_quest(player_id, quest_id)` — checks prerequisites (all prerequisite quests must be completed)
- [x] Implement `get_rewards(quest_id)` — returns reward data for distribution
- [x] Add `quest_started`, `quest_completed`, `objective_updated` signals
- [x] Replace existing `questManager/quest_manager.gd` autoload with the new script (keep same node name for autoload compatibility)

### 3. Multiplayer — Server Validation

- [x] Add `request_quest_start` RPC (client → server): Server validates prerequisites, starts quest, broadcasts to client
- [x] Add `request_quest_progress` RPC (client → server): Server validates objective progress, updates state, broadcasts to client
- [x] Add `request_quest_completion` RPC (client → server): Server validates all objectives complete, distributes rewards, broadcasts to client
- [x] Add `quest_state_update` RPC (server → client): Syncs quest state changes to the owning player
- [x] Ensure all quest state lives on server; clients only hold local cache for UI

### 4. NPC Quest Giver

- [x] Create `npc_quest_giver.gd` (extends Area3D): Holds `@export var offered_quests: Array[QuestData]` — replaces old QuestGiver
- [x] Implement proximity detection: Show interact prompt when player enters area
- [x] Implement interaction: Open NPC dialog UI showing available quests (not yet started/completed, prerequisites met) and completable quests (all objectives done)
- [x] Implement quest start/complete flow: Player clicks → RPC to server → server validates → UI updates
- [x] Support multiple quests per NPC and prerequisite chains

### 5. UI — Quest Log Panel

- [x] Create `quest_log_panel.tscn` (Control scene): Panel with scrollable list of active quests, each showing title + objective progress bars
- [x] Create `quest_log_entry.tscn` (Control scene): Individual quest entry with title label, objective labels (e.g., "Kill wolves: 3/5"), completion indicator
- [x] Create `quest_log.gd`: Toggles visibility on `quest_log` input action, populates from QuestManager state, listens to quest signals for live updates
- [x] Add `quest_log` input action to `project.godot` mapped to J key

### 6. UI — Current Quest Tracker

- [x] Create `quest_tracker.tscn` (Control scene): Small HUD panel (top-right or top-left) showing current quest title + primary objective progress
- [x] Create `quest_tracker.gd`: Auto-selects newest active quest or quest with most recent progress update; updates live via QuestManager signals
- [x] Add tracker to main game scene or as autoload (attached to a root node)

### 7. Reward Distribution

- [x] Implement `distribute_rewards(player_id, quest_id)` in QuestManager: Gives gold, XP, and items from quest rewards
- [x] Integrate gold with existing currency system (add `gold` property to player/combat if not present)
- [x] Integrate XP with `ExperienceComponent.add_experience_points()`
- [x] Integrate item rewards with `Inventory.add_item()`

### 8. Objective Tracking — Kill & Collect

- [x] Implement kill tracking: Connect to enemy death events; when an enemy dies, check if it matches any active quest objective and call `add_progress`
- [x] Implement collect tracking: Hook into `Inventory.add_item()`; when item added, check if it matches any active quest objective and call `add_progress`
- [x] Implement visit tracking: Create `quest_location.gd` (Area3D) that triggers progress when player enters

### 9. Migration & Cleanup

- [ ] Remove old `Quest`, `QuestResource`, `QuestGiver`, `SearchQuest`, `WantedTargetDummyQuest` classes (or mark as deprecated)
- [ ] Update any scenes that reference old quest system nodes
- [ ] Verify existing quest-related `.tres` files migrate to new format or are replaced

## Notes

- **Server-authoritative**: All quest state changes go through server RPCs. Client UI is purely a cache.
- **Extensibility**: New objective/reward types are added by extending the enum and adding handlers in `add_progress`/`distribute_rewards`.
- **Data-driven**: Quest content lives in `.tres` files. No code changes needed to add new quests.
- **Prerequisites**: `prerequisites` array in QuestData. `can_start_quest()` checks all prereq quests are in `completed_quests`.
- **Gold currency**: Player currently has no gold property. Will need to add one (likely on CombatComponent or a new Wallet component).
- **Existing QuestManager autoload**: The current `questManager/quest_manager.gd` is a simple UI wrapper. It will be replaced entirely.
