/**
 * zpo_zomboeing.sp
 *
 * NavBot ZPS objective support module for the zpo_zomboeing map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.23.3
 * Author: Claude.ai guided by DNA.styx
 *
 * Status: {good / usable / partially complete / unusable}
 *
 * Issues: {description of things that do not work, or "none known"}
 */

static char s_CrateNames[3][8] = { "cb_one", "cb2", "cb4" };
static char s_ReceiverNames[3][8] = { "cb1_rec", "cb2_rec", "cb4_rec" };
static int s_CrateRefs[3];
static bool s_CrateDelivered[3];
static bool s_CratesActive;
static NavBotZPSObjectiveTypes s_CrateMode;
static int s_CrateModeIndex;
static bool s_LoadingTruck;
static bool s_CellActive;
static int s_CellRef;
static NavBotZPSObjectiveTypes s_CellMode;
static char s_SealNames[3][10] = { "seal1_cp", "seal2_cp", "seal3_cp" };
static bool s_Sealed[3];
static int s_RoundId;

void ZPOZomboeing_Init()
{
	g_ThinkFunc = ZPOZomboeing_Think;

	s_RoundId++;
	s_CratesActive = false;
	s_LoadingTruck = false;
	s_CellActive = false;
	s_CellRef = INVALID_ENT_REFERENCE;
	s_CellMode = NAVBOT_ZPS_OBJECTIVE_NONE;
	s_CrateMode = NAVBOT_ZPS_OBJECTIVE_NONE;
	s_CrateModeIndex = -1;

	for (int i = 0; i < sizeof(s_CrateNames); i++)
	{
		s_CrateRefs[i] = INVALID_ENT_REFERENCE;
		s_CrateDelivered[i] = false;
	}

	int counter = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "delzone_counter");

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find delzone_counter!");
		return;
	}

	HookSingleEntityOutput(counter, "OnHitMax", ZPOZomboeing_OpenTowerDoor, true);

	int dropzone = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_teleport", "cb_four_delzone");

	if (dropzone == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find cb_four_delzone!");
		return;
	}

	HookSingleEntityOutput(dropzone, "OnStartTouch", ZPOZomboeing_OnCrateDelivered, true);

	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_once", "human_start_trigger_once");

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find human_start_trigger_once!");
		return;
	}

	HookSingleEntityOutput(trigger, "OnStartTouch", ZPOZomboeing_FindSupplies, true);
}

void ZPOZomboeing_Think()
{
	if (s_CratesActive)
	{
		ZPOZomboeing_UpdateCrateObjective();
	}

	if (s_CellActive)
	{
		ZPOZomboeing_UpdateCellObjective();
	}
}

static void ZPOZomboeing_ChatMsgSurvivors(const char[] msg)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}
}

static int ZPOZomboeing_GetCrateIndex(int entity)
{
	for (int i = 0; i < sizeof(s_CrateRefs); i++)
	{
		if (s_CrateRefs[i] != INVALID_ENT_REFERENCE && EntRefToEntIndex(s_CrateRefs[i]) == entity)
		{
			return i;
		}
	}

	return -1;
}

static void ZPOZomboeing_UpdateCrateObjective()
{
	int found = -1;
	NavBotZPSObjectiveTypes mode = NAVBOT_ZPS_OBJECTIVE_NONE;

	for (int i = 0; i < sizeof(s_CrateNames); i++)
	{
		if (s_CrateDelivered[i])
		{
			continue;
		}

		int crate = EntRefToEntIndex(s_CrateRefs[i]);

		if (crate == INVALID_ENT_REFERENCE)
		{
			s_CrateDelivered[i] = true;
			continue;
		}

		if (GetEntPropEnt(crate, Prop_Send, "m_hOwner") != -1)
		{
			found = i;
			mode = NAVBOT_ZPS_OBJECTIVE_DROP_ITEM;
			break;
		}

		if (found == -1)
		{
			found = i;
			mode = NAVBOT_ZPS_OBJECTIVE_FIND_ITEM;
		}
	}

	if (mode == NAVBOT_ZPS_OBJECTIVE_NONE && s_LoadingTruck)
	{
		mode = NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY;
	}

	if (mode == s_CrateMode && found == s_CrateModeIndex)
	{
		return;
	}

	s_CrateMode = mode;
	s_CrateModeIndex = found;

	if (mode == NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY)
	{
		int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_once", "fork_start_hotwire");

		if (trigger == INVALID_ENT_REFERENCE)
		{
			s_CrateMode = NAVBOT_ZPS_OBJECTIVE_NONE;
			NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
			NavBotZPSModInterface.ResetObjective();
			return;
		}

		ZPOZomboeing_ChatMsgSurvivors("Get in the truck!");

		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
		return;
	}

	if (mode == NAVBOT_ZPS_OBJECTIVE_NONE)
	{
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
		NavBotZPSModInterface.ResetObjective();
		return;
	}

	int crate = EntRefToEntIndex(s_CrateRefs[found]);

	if (mode == NAVBOT_ZPS_OBJECTIVE_FIND_ITEM)
	{
		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveItemSearchID(s_CrateNames[found]);
		NavBotZPSModInterface.SetObjectiveGenericTargetEntity(crate);
		NavBotZPSModInterface.SetObjectiveDetectionRadius(999999.0);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);
		return;
	}

	int target;

	if (s_LoadingTruck)
	{
		target = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_itemreceiver", s_ReceiverNames[found]);

		if (target == INVALID_ENT_REFERENCE)
		{
			LogError("zpo_zomboeing: Failed to find %s!", s_ReceiverNames[found]);
			return;
		}
	}
	else
	{
		target = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_teleport", "cb_four_delzone");

		if (target == INVALID_ENT_REFERENCE)
		{
			LogError("zpo_zomboeing: Failed to find cb_four_delzone!");
			return;
		}
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID(s_CrateNames[found]);
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(crate);
	NavBotZPSModInterface.SetObjectiveItemUseTarget(target);
	NavBotZPSModInterface.SetObjectiveDetectionRadius(64.0);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DROP_ITEM);
}

static void ZPOZomboeing_OnCrateDelivered(const char[] output, int caller, int activator, float delay)
{
	HookSingleEntityOutput(caller, "OnStartTouch", ZPOZomboeing_OnCrateDelivered, true);

	int index = ZPOZomboeing_GetCrateIndex(activator);

	if (index == -1)
	{
		return;
	}

	s_CrateDelivered[index] = true;

	if (s_CratesActive && !s_LoadingTruck)
	{
		ZPOZomboeing_UpdateCrateObjective();
	}
}

/**
 * Phase: 0 - Find supplies
 * Summary: Deliver the supply crates to the drop port.
 * Entity: trigger_once, item_deliver, trigger_teleport
 * Bot action: FIND_ITEM, then DROP_ITEM
 * Confirmation: The delivery counter hits its max.
 */
static void ZPOZomboeing_FindSupplies(const char[] output, int caller, int activator, float delay)
{
	ZPOZomboeing_ChatMsgSurvivors("Find the supply crates and take them to the drop port!");

	for (int i = 0; i < sizeof(s_CrateNames); i++)
	{
		int crate = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", s_CrateNames[i]);

		if (crate == INVALID_ENT_REFERENCE)
		{
			s_CrateDelivered[i] = true;
			continue;
		}

		s_CrateRefs[i] = EntIndexToEntRef(crate);
	}

	s_CratesActive = true;
	ZPOZomboeing_UpdateCrateObjective();
}

/**
 * Phase: 1 - Open tower door
 * Summary: Open the tower door.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The tower door button is pressed.
 */
static void ZPOZomboeing_OpenTowerDoor(const char[] output, int caller, int activator, float delay)
{
	s_CratesActive = false;
	s_CrateMode = NAVBOT_ZPS_OBJECTIVE_NONE;

	ZPOZomboeing_ChatMsgSurvivors("Open the tower door!");

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "tdd_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find tdd_button!");
		return;
	}

	int finish = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_relay", "finish");

	if (finish == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find finish!");
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOZomboeing_UseKeyboard, true);
	HookSingleEntityOutput(finish, "OnTrigger", ZPOZomboeing_LoadTruck, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 2 - Use keyboard
 * Summary: Start the lockdown override at the tower keyboard.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The override timer starts.
 */
static void ZPOZomboeing_UseKeyboard(const char[] output, int caller, int activator, float delay)
{
	ZPOZomboeing_ChatMsgSurvivors("Use the keyboard in the control tower!");

	int keyboard = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "keyboard");

	if (keyboard == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find keyboard!");
		return;
	}

	int start = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_relay", "start");

	if (start == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find start!");
		return;
	}

	HookSingleEntityOutput(start, "OnTrigger", ZPOZomboeing_HoldTower, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(keyboard);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 3 - Hold tower
 * Summary: Stay in the control room until the override completes.
 * Entity: logic_relay
 * Bot action: MOVETO
 * Confirmation: The override timer finishes.
 */
static void ZPOZomboeing_HoldTower(const char[] output, int caller, int activator, float delay)
{
	ZPOZomboeing_ChatMsgSurvivors("Stay in the control room until the lockdown is lifted!");

	int end = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_relay", "end");

	if (end == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find end!");
		return;
	}

	HookSingleEntityOutput(end, "OnTrigger", ZPOZomboeing_UseKeyboard, true);

	float goal[3] = { -8675.4, 10156.3, 4804.0 };

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	CanAllBotsReachGoal(goal);
}

/**
 * Phase: 4 - Load truck
 * Summary: Load the crates onto the truck and get in.
 * Entity: item_deliver, trigger_itemreceiver, trigger_once
 * Bot action: FIND_ITEM, DROP_ITEM, then MOVE_TO_ENTITY
 * Confirmation: The truck counter hits its max.
 */
static void ZPOZomboeing_LoadTruck(const char[] output, int caller, int activator, float delay)
{
	int counter = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "cb_counter");

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find cb_counter!");
		return;
	}

	HookSingleEntityOutput(counter, "OnHitMax", ZPOZomboeing_Hotwire, true);

	ZPOZomboeing_ChatMsgSurvivors("Load the supply crates onto the truck!");

	for (int i = 0; i < sizeof(s_CrateNames); i++)
	{
		s_CrateDelivered[i] = false;
	}

	s_LoadingTruck = true;
	s_CratesActive = true;
	s_CrateMode = NAVBOT_ZPS_OBJECTIVE_NONE;
	s_CrateModeIndex = -1;

	// The hotwire trigger is enabled shortly after the lockdown ends.
	CreateTimer(1.5, ZPOZomboeing_StartLoading, s_RoundId, TIMER_FLAG_NO_MAPCHANGE);
}

static Action ZPOZomboeing_StartLoading(Handle timer, int roundId)
{
	if (roundId == s_RoundId && s_CratesActive)
	{
		ZPOZomboeing_UpdateCrateObjective();
	}

	return Plugin_Stop;
}

/**
 * Phase: 5 - Hotwire
 * Summary: Hotwire the truck.
 * Entity: trigger_capturepoint_zp
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The capture point is captured.
 */
static void ZPOZomboeing_Hotwire(const char[] output, int caller, int activator, float delay)
{
	s_CratesActive = false;
	s_LoadingTruck = false;
	s_CrateMode = NAVBOT_ZPS_OBJECTIVE_NONE;

	int point = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_capturepoint_zp", "hotwire_capturepoint");

	if (point == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find hotwire_capturepoint!");
		return;
	}

	HookSingleEntityOutput(point, "OnHumanCaptureCompleted", ZPOZomboeing_RideTruck, true);

	ZPOZomboeing_ChatMsgSurvivors("Hotwire the truck!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(point);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 6 - Ride truck
 * Summary: Ride the truck to the gate.
 * Entity: trigger_multiple, path_track
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The truck reaches the gate.
 */
static void ZPOZomboeing_RideTruck(const char[] output, int caller, int activator, float delay)
{
	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_multiple", "fork_trg");

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find fork_trg!");
		return;
	}

	int track = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "fp10");

	if (track == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find fp10!");
		return;
	}

	HookSingleEntityOutput(track, "OnPass", ZPOZomboeing_FindKeys, true);

	ZPOZomboeing_ChatMsgSurvivors("Stay on the truck and ride it to the gate!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 7 - Find keys
 * Summary: Find the keys and unlock the gate controls.
 * Entity: item_deliver, trigger_useable
 * Bot action: USE_ITEM
 * Confirmation: The keys are used.
 */
static void ZPOZomboeing_FindKeys(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 9123069;
	int lock = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_useable", hammerid);

	if (lock == INVALID_ENT_REFERENCE)
	{
		// Keys already used.
		ZPOZomboeing_OpenGate("", -1, -1, 0.0);
		return;
	}

	int keys = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "keys");

	if (keys == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find keys!");
		return;
	}

	HookSingleEntityOutput(lock, "OnUsed", ZPOZomboeing_OpenGate, true);

	ZPOZomboeing_ChatMsgSurvivors("Find the keys and unlock the gate controls!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID("keys");
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(keys);
	NavBotZPSModInterface.SetObjectiveItemUseTarget(lock);
	NavBotZPSModInterface.SetObjectiveDetectionRadius(999999.0);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_ITEM);
}

/**
 * Phase: 8 - Open gate
 * Summary: Open the hangar gate.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The gate is fully open.
 */
static void ZPOZomboeing_OpenGate(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "gate_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find gate_button!");
		return;
	}

	int gate = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "gate");

	if (gate == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find gate!");
		return;
	}

	HookSingleEntityOutput(gate, "OnFullyOpen", ZPOZomboeing_RideToHangar, true);

	ZPOZomboeing_ChatMsgSurvivors("Open the hangar gate!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 9 - Ride to hangar
 * Summary: Ride the truck to the hangar.
 * Entity: trigger_multiple, path_track
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The truck reaches the hangar.
 */
static void ZPOZomboeing_RideToHangar(const char[] output, int caller, int activator, float delay)
{
	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_multiple", "fork_trg");

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find fork_trg!");
		return;
	}

	int track = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "fp16");

	if (track == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find fp16!");
		return;
	}

	HookSingleEntityOutput(track, "OnPass", ZPOZomboeing_WaitForCargo, true);

	ZPOZomboeing_ChatMsgSurvivors("Get back on the truck and ride it to the hangar!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 10 - Wait for cargo
 * Summary: Wait for the cargo to be loaded into the plane.
 * Entity: func_door_rotating
 * Bot action: none
 * Confirmation: The cargo hatch closes.
 */
static void ZPOZomboeing_WaitForCargo(const char[] output, int caller, int activator, float delay)
{
	int hatch = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door_rotating", "hatch_door");

	if (hatch == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find hatch_door!");
		return;
	}

	HookSingleEntityOutput(hatch, "OnFullyClosed", ZPOZomboeing_InstallPowerCell, true);

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 11 - Install power cell
 * Summary: Deliver the power cell to the plane.
 * Entity: item_deliver, trigger_itemreceiver, math_counter
 * Bot action: FIND_ITEM, then DROP_ITEM
 * Confirmation: The takeoff counter hits its max.
 */
static void ZPOZomboeing_InstallPowerCell(const char[] output, int caller, int activator, float delay)
{
	int counter = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "takeoff");

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find takeoff!");
		return;
	}

	HookSingleEntityOutput(counter, "OnHitMax", ZPOZomboeing_OpenThrottle, true);

	ZPOZomboeing_ChatMsgSurvivors("Find the power cell and install it in the plane!");

	// The power cell is spawned by the hatch closing.
	CreateTimer(1.0, ZPOZomboeing_StartPowerCell, s_RoundId, TIMER_FLAG_NO_MAPCHANGE);
}

static Action ZPOZomboeing_StartPowerCell(Handle timer, int roundId)
{
	if (roundId != s_RoundId)
	{
		return Plugin_Stop;
	}

	int cell = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "gear4");

	if (cell == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find gear4!");
		return Plugin_Stop;
	}

	s_CellRef = EntIndexToEntRef(cell);
	s_CellMode = NAVBOT_ZPS_OBJECTIVE_NONE;
	s_CellActive = true;
	ZPOZomboeing_UpdateCellObjective();

	return Plugin_Stop;
}

static void ZPOZomboeing_UpdateCellObjective()
{
	int cell = EntRefToEntIndex(s_CellRef);
	NavBotZPSObjectiveTypes mode = NAVBOT_ZPS_OBJECTIVE_NONE;

	if (cell != INVALID_ENT_REFERENCE)
	{
		mode = (GetEntPropEnt(cell, Prop_Send, "m_hOwner") != -1) ? NAVBOT_ZPS_OBJECTIVE_DROP_ITEM : NAVBOT_ZPS_OBJECTIVE_FIND_ITEM;
	}

	if (mode == s_CellMode)
	{
		return;
	}

	s_CellMode = mode;

	if (mode == NAVBOT_ZPS_OBJECTIVE_NONE)
	{
		s_CellActive = false;
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
		NavBotZPSModInterface.ResetObjective();
		return;
	}

	if (mode == NAVBOT_ZPS_OBJECTIVE_FIND_ITEM)
	{
		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveItemSearchID("gear4");
		NavBotZPSModInterface.SetObjectiveGenericTargetEntity(cell);
		NavBotZPSModInterface.SetObjectiveDetectionRadius(999999.0);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);
		return;
	}

	int receiver = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_itemreceiver", "pwr_deliver_zone");

	if (receiver == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find pwr_deliver_zone!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID("gear4");
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(cell);
	NavBotZPSModInterface.SetObjectiveItemUseTarget(receiver);
	NavBotZPSModInterface.SetObjectiveDetectionRadius(128.0);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DROP_ITEM);
}

/**
 * Phase: 12 - Open throttle
 * Summary: Push the throttle in the cockpit.
 * Entity: func_button, func_door_rotating
 * Bot action: USE_BUTTON
 * Confirmation: The throttle is fully open.
 */
static void ZPOZomboeing_OpenThrottle(const char[] output, int caller, int activator, float delay)
{
	s_CellActive = false;

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "throttle_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find throttle_button!");
		return;
	}

	int throttle = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door_rotating", "throttle");

	if (throttle == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find throttle!");
		return;
	}

	HookSingleEntityOutput(throttle, "OnFullyOpen", ZPOZomboeing_BoardPlane, true);

	ZPOZomboeing_ChatMsgSurvivors("Push the throttle in the cockpit!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 13 - Board plane
 * Summary: Board the plane before it takes off.
 * Entity: game_timer
 * Bot action: MOVETO
 * Confirmation: The boarding timer ends.
 */
static void ZPOZomboeing_BoardPlane(const char[] output, int caller, int activator, float delay)
{
	int timer = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "game_timer", "board_jet_timer");

	if (timer == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find board_jet_timer!");
		return;
	}

	HookSingleEntityOutput(timer, "OnTimerEnd", ZPOZomboeing_SealCargo, true);

	ZPOZomboeing_ChatMsgSurvivors("Board the plane before it takes off!");

	float goal[3] = { -5785.9, 13629.9, 3807.0 };

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	CanAllBotsReachGoal(goal);
}

/**
 * Phase: 14 - Seal cargo
 * Summary: Capture the three seal points to close the cargo bay.
 * Entity: trigger_capturepoint_zp, math_counter
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The seal counter hits its max.
 */
static void ZPOZomboeing_SealCargo(const char[] output, int caller, int activator, float delay)
{
	int counter = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "seal_counter");

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_zomboeing: Failed to find seal_counter!");
		return;
	}

	HookSingleEntityOutput(counter, "OnHitMax", ZPOZomboeing_ClearCabin, true);

	for (int i = 0; i < sizeof(s_SealNames); i++)
	{
		s_Sealed[i] = false;
	}

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();

	// The seal points are enabled shortly after takeoff.
	CreateTimer(14.0, ZPOZomboeing_StartSealing, s_RoundId, TIMER_FLAG_NO_MAPCHANGE);
}

static Action ZPOZomboeing_StartSealing(Handle timer, int roundId)
{
	if (roundId != s_RoundId)
	{
		return Plugin_Stop;
	}

	ZPOZomboeing_ChatMsgSurvivors("Seal the cargo bay!");

	for (int i = 0; i < sizeof(s_SealNames); i++)
	{
		int point = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_capturepoint_zp", s_SealNames[i]);

		if (point == INVALID_ENT_REFERENCE)
		{
			LogError("zpo_zomboeing: Failed to find %s!", s_SealNames[i]);
			continue;
		}

		HookSingleEntityOutput(point, "OnHumanCaptureCompleted", ZPOZomboeing_OnSealCaptured, true);
	}

	ZPOZomboeing_SealNext();

	return Plugin_Stop;
}

static void ZPOZomboeing_OnSealCaptured(const char[] output, int caller, int activator, float delay)
{
	for (int i = 0; i < sizeof(s_SealNames); i++)
	{
		if (caller == FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_capturepoint_zp", s_SealNames[i]))
		{
			s_Sealed[i] = true;
		}
	}

	ZPOZomboeing_SealNext();
}

static void ZPOZomboeing_SealNext()
{
	for (int i = 0; i < sizeof(s_SealNames); i++)
	{
		if (s_Sealed[i])
		{
			continue;
		}

		int point = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_capturepoint_zp", s_SealNames[i]);

		if (point == INVALID_ENT_REFERENCE)
		{
			continue;
		}

		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveGenericTargetEntity(point);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
		return;
	}

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 15 - Clear cabin
 * Summary: Kill the zombies left in the cabin.
 * Entity: math_counter
 * Bot action: none
 * Confirmation: The map ends the round.
 */
static void ZPOZomboeing_ClearCabin(const char[] output, int caller, int activator, float delay)
{
	ZPOZomboeing_ChatMsgSurvivors("Kill the zombies left in the cabin!");

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}
