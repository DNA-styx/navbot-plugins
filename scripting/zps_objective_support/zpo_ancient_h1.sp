/**
 * zpo_ancient_h1.sp
 *
 * NavBot ZPS objective support module for the zpo_ancient_h1 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.7.2
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 *   Phase 19 (Call elevator): bots crowd call_elevator_button and do not press it
 *   Phase 13 (Refuel): human only
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

#define ZPOANCIENTH1_BOARD_UPPER 383442
#define ZPOANCIENTH1_BOARD_LOWER 407128
#define ZPOANCIENTH1_LADDER_BOARD_UPPER 104197
#define ZPOANCIENTH1_LADDER_BOARD_LOWER 104276
#define ZPOANCIENTH1_GATE_X -920.0

static bool s_bFuelled;
static bool s_bGeneratorArrived;
static bool s_bWaitingForSurvivorsInside;
static bool s_bWaitingForSurvivorsInCar;

void ZPOAncientH1_Init()
{
	g_ThinkFunc = ZPOAncientH1_Think;

	s_bFuelled = false;
	s_bGeneratorArrived = false;
	s_bWaitingForSurvivorsInside = false;
	s_bWaitingForSurvivorsInCar = false;

	ZPOAncientH1_FindValve();
}

void ZPOAncientH1_Think()
{
	if (s_bWaitingForSurvivorsInside && ZPOAncientH1_AllSurvivorsInside())
	{
		s_bWaitingForSurvivorsInside = false;
		ZPOAncientH1_CloseGate();
	}

	if (s_bWaitingForSurvivorsInCar && ZPOAncientH1_AllSurvivorsInCar())
	{
		s_bWaitingForSurvivorsInCar = false;
		ZPOAncientH1_CloseElevatorDoors();
	}
}

static void ZPOAncientH1_ChatMsgSurvivors(const char[] msg)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}
}

// True when every alive survivor is inside the elevator car, behind elevator_doors1.
static bool ZPOAncientH1_AllSurvivorsInCar()
{
	float pos[3];

	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client) || GetClientTeam(client) != 2 || !IsPlayerAlive(client))
		{
			continue;
		}

		GetClientAbsOrigin(client, pos);

		if (pos[1] < 3490.0 || pos[0] < -1095.0 || pos[0] > -950.0)
		{
			return false;
		}
	}

	return true;
}

// True when every alive survivor is on the elevator side of the gate.
static bool ZPOAncientH1_AllSurvivorsInside()
{
	float pos[3];

	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client) || GetClientTeam(client) != 2 || !IsPlayerAlive(client))
		{
			continue;
		}

		GetClientAbsOrigin(client, pos);

		if (pos[0] > ZPOANCIENTH1_GATE_X)
		{
			return false;
		}
	}

	return true;
}

/**
 * Phase: 0 - Find valve
 * Summary: Wait for the barricade props to spawn.
 * Entity: item_deliver, point_template
 * Bot action: none
 * Confirmation: The barricade props spawn (or already exist), or the valve is picked up.
 */
static void ZPOAncientH1_FindValve()
{
	int valve = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "valve1");

	if (valve == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find valve1 item_deliver!");
		return;
	}

	int spawner = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "point_template", "temp_predicted_ent");

	if (spawner == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find temp_predicted_ent point_template!");
		return;
	}

	HookSingleEntityOutput(valve, "OnItemTaken", ZPOAncientH1_GreenDoor1, true);

	ZPOAncientH1_ChatMsgSurvivors("Find the valve in the basement!");

	NavBotZPSModInterface.ResetObjective();

	// The template spawns the props 1s after map spawn, which can be before this runs.
	if (FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_physics", ZPOANCIENTH1_BOARD_UPPER) != INVALID_ENT_REFERENCE
		|| FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_physics", ZPOANCIENTH1_BOARD_LOWER) != INVALID_ENT_REFERENCE)
	{
		ZPOAncientH1_BreakBarricades("", spawner, -1, 0.0);
		return;
	}

	HookSingleEntityOutput(spawner, "OnEntitySpawned", ZPOAncientH1_BreakBarricades, true);
}

/**
 * Phase: 1 - Break barricades
 * Summary: Break the boards blocking the route to the valve.
 * Entity: prop_physics
 * Bot action: DESTROY_ENTITY, then FIND_ITEM
 * Confirmation: Each board breaks; the valve being picked up ends the phase.
 */
static void ZPOAncientH1_BreakBarricades(const char[] output, int caller, int activator, float delay)
{
	// A breaking board still exists when its OnBreak fires, so the caller is skipped.
	int board = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_physics", ZPOANCIENTH1_BOARD_UPPER);

	if (board == INVALID_ENT_REFERENCE || board == caller)
	{
		board = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_physics", ZPOANCIENTH1_BOARD_LOWER);
	}

	if (board == caller)
	{
		board = INVALID_ENT_REFERENCE;
	}

	if (board == INVALID_ENT_REFERENCE)
	{
		int valve = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "valve1");

		if (valve == INVALID_ENT_REFERENCE)
		{
			LogError("zpo_ancient_h1: Failed to find valve1 item_deliver!");
			return;
		}

		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveItemSearchID("valve1");
		NavBotZPSModInterface.SetObjectiveGenericTargetEntity(valve);
		NavBotZPSModInterface.SetObjectiveDetectionRadius(999999.0);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);
		return;
	}

	HookSingleEntityOutput(board, "OnBreak", ZPOAncientH1_BreakBarricades, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(board);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
}

/**
 * Phase: 2 - Green Door 1
 * Summary: Turn the valve on Green Door 1.
 * Entity: item_deliver, trigger_useable, trigger_once
 * Bot action: USE_ITEM, re-issued on every valve use
 * Confirmation: A survivor passes through Green Door 1.
 */
// NavBot's USE_BUTTON hold support for momentary_rot_button cannot be used here:
// the valve's momentary_rot_button is not usable directly (no Use Activates, not solid)
// and is turned only through an item-gated trigger_useable, which USE_ITEM presses once.
// Each use turns the valve a step, so the objective is re-issued after every use.
static void ZPOAncientH1_GreenDoor1(const char[] output, int caller, int activator, float delay)
{
	int upper = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_physics", ZPOANCIENTH1_BOARD_UPPER);

	if (upper != INVALID_ENT_REFERENCE)
	{
		UnhookSingleEntityOutput(upper, "OnBreak", ZPOAncientH1_BreakBarricades);
	}

	int lower = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_physics", ZPOANCIENTH1_BOARD_LOWER);

	if (lower != INVALID_ENT_REFERENCE)
	{
		UnhookSingleEntityOutput(lower, "OnBreak", ZPOAncientH1_BreakBarricades);
	}

	int spawner = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "point_template", "temp_predicted_ent");

	if (spawner != INVALID_ENT_REFERENCE)
	{
		UnhookSingleEntityOutput(spawner, "OnEntitySpawned", ZPOAncientH1_BreakBarricades);
	}

	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_once", "survivor_trigger1");

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find survivor_trigger1 trigger_once!");
		return;
	}

	int useable = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_useable", "valve_useable1");

	if (useable == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find valve_useable1 trigger_useable!");
		return;
	}

	HookSingleEntityOutput(trigger, "OnStartTouch", ZPOAncientH1_ReachLadderRoom, true);
	HookSingleEntityOutput(useable, "OnUsed", ZPOAncientH1_ReissueValveUse, false);

	ZPOAncientH1_ChatMsgSurvivors("Valve found, take it to the Green Door and turn it!");

	ZPOAncientH1_ReissueValveUse("", caller, activator, 0.0);
}

static void ZPOAncientH1_ReissueValveUse(const char[] output, int caller, int activator, float delay)
{
	int valve = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "valve1");

	if (valve == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find valve1 item_deliver!");
		return;
	}

	int useable = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_useable", "valve_useable1");

	if (useable == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find valve_useable1 trigger_useable!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID("valve1");
	NavBotZPSModInterface.SetObjectiveItemUseTarget(useable);
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(valve);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_ITEM);
}

/**
 * Phase: 3 - Reach ladder room
 * Summary: Break the doorway boards, then head to the ladder room to start the fuse search.
 * Entity: prop_physics, trigger_once
 * Bot action: DESTROY_ENTITY, then MOVE_TO_ENTITY
 * Confirmation: Each board breaks; a survivor enters the ladder room (or already has).
 */
static void ZPOAncientH1_ReachLadderRoom(const char[] output, int caller, int activator, float delay)
{
	int useable = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_useable", "valve_useable1");

	if (useable != INVALID_ENT_REFERENCE)
	{
		UnhookSingleEntityOutput(useable, "OnUsed", ZPOAncientH1_ReissueValveUse);
	}

	// A breaking board still exists when its OnBreak fires, so the caller is skipped.
	int board = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_physics", ZPOANCIENTH1_LADDER_BOARD_UPPER);

	if (board == INVALID_ENT_REFERENCE || board == caller)
	{
		board = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_physics", ZPOANCIENTH1_LADDER_BOARD_LOWER);
	}

	if (board != INVALID_ENT_REFERENCE && board != caller)
	{
		HookSingleEntityOutput(board, "OnBreak", ZPOAncientH1_ReachLadderRoom, true);

		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveGenericTargetEntity(board);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
		return;
	}

	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_once", "survivor_trigger8");

	// The trigger_once removes itself once a survivor has touched it.
	if (trigger == INVALID_ENT_REFERENCE)
	{
		ZPOAncientH1_GoToFusebox("", caller, activator, 0.0);
		return;
	}

	HookSingleEntityOutput(trigger, "OnStartTouch", ZPOAncientH1_GoToFusebox, true);

	ZPOAncientH1_ChatMsgSurvivors("Green Door is open, keep moving to the ladder!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 4 - Go to fusebox
 * Summary: Head to the fusebox.
 * Entity: prop_dynamic, env_entity_maker
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The fuse spawns (or already has).
 */
static void ZPOAncientH1_GoToFusebox(const char[] output, int caller, int activator, float delay)
{
	int fusebox = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "prop_dynamic", "fusebox");

	if (fusebox == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find fusebox prop_dynamic!");
		return;
	}

	if (FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "fuse1") != INVALID_ENT_REFERENCE)
	{
		ZPOAncientH1_FindFuse("", caller, activator, 0.0);
		return;
	}

	int maker = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "env_entity_maker", "maker_fuse1");

	if (maker == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find maker_fuse1 env_entity_maker!");
		return;
	}

	HookSingleEntityOutput(maker, "OnEntitySpawned", ZPOAncientH1_FindFuse, true);

	ZPOAncientH1_ChatMsgSurvivors("Get to the fusebox!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(fusebox);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 5 - Find fuse
 * Summary: Find the new fuse.
 * Entity: item_deliver
 * Bot action: FIND_ITEM
 * Confirmation: The fuse is picked up.
 */
static void ZPOAncientH1_FindFuse(const char[] output, int caller, int activator, float delay)
{
	int fuse = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "fuse1");

	if (fuse == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find fuse1 item_deliver!");
		return;
	}

	HookSingleEntityOutput(fuse, "OnItemTaken", ZPOAncientH1_UseFuse, true);

	ZPOAncientH1_ChatMsgSurvivors("The fuse is broken, find a new one!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID("fuse1");
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(fuse);
	NavBotZPSModInterface.SetObjectiveDetectionRadius(1024.0);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);
}

/**
 * Phase: 6 - Use fuse
 * Summary: Put the fuse in the fusebox.
 * Entity: item_deliver, trigger_useable, point_template
 * Bot action: USE_ITEM
 * Confirmation: The ladder lever spawns.
 */
static void ZPOAncientH1_UseFuse(const char[] output, int caller, int activator, float delay)
{
	int fuse = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "fuse1");

	if (fuse == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find fuse1 item_deliver!");
		return;
	}

	int useable = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_useable", "fusebox_button1");

	if (useable == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find fusebox_button1 trigger_useable!");
		return;
	}

	int lever = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "point_template", "temp_fusebox_button2");

	if (lever == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find temp_fusebox_button2 point_template!");
		return;
	}

	HookSingleEntityOutput(lever, "OnEntitySpawned", ZPOAncientH1_PullLever, true);

	ZPOAncientH1_ChatMsgSurvivors("Got the fuse, put it in the fusebox!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID("fuse1");
	NavBotZPSModInterface.SetObjectiveItemUseTarget(useable);
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(fuse);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_ITEM);
}

/**
 * Phase: 7 - Pull lever
 * Summary: Pull the fusebox lever to unlock the ladder.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The lever is pressed.
 */
static void ZPOAncientH1_PullLever(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "fusebox_button2");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find fusebox_button2 func_button!");
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOAncientH1_WaitForCage, true);

	ZPOAncientH1_ChatMsgSurvivors("Fuse is in, pull the lever!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 8 - Wait for ladder cage
 * Summary: Wait while the ladder cage lowers.
 * Entity: func_door
 * Bot action: none
 * Confirmation: The cage is fully down.
 */
static void ZPOAncientH1_WaitForCage(const char[] output, int caller, int activator, float delay)
{
	int cage = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "ladder_blockdoor");

	if (cage == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find ladder_blockdoor func_door!");
		return;
	}

	HookSingleEntityOutput(cage, "OnFullyOpen", ZPOAncientH1_GreenDoor2, true);

	ZPOAncientH1_ChatMsgSurvivors("The ladder cage is lowering, hold here!");

	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 9 - Green Door 2
 * Summary: Take the valve up the ladder and turn it on Green Door 2.
 * Entity: item_deliver, trigger_useable, func_movelinear
 * Bot action: USE_ITEM, re-issued on every valve use
 * Confirmation: Green Door 2 is fully open.
 */
// Same valve mechanism as Green Door 1: each use turns the valve a step.
static void ZPOAncientH1_GreenDoor2(const char[] output, int caller, int activator, float delay)
{
	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_once", "survivor_trigger2");

	// Already done by a player before this phase started.
	if (trigger == INVALID_ENT_REFERENCE)
	{
		ZPOAncientH1_TryExitDoor("", caller, activator, 0.0);
		return;
	}

	int useable = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_useable", "valve_useable2");

	if (useable == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find valve_useable2 trigger_useable!");
		return;
	}

	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_movelinear", "green_door2");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find green_door2 func_movelinear!");
		return;
	}

	HookSingleEntityOutput(trigger, "OnStartTouch", ZPOAncientH1_TryExitDoor, true);
	HookSingleEntityOutput(door, "OnFullyOpen", ZPOAncientH1_ThroughGreenDoor2, true);
	HookSingleEntityOutput(useable, "OnUsed", ZPOAncientH1_ReissueValveUse2, false);

	ZPOAncientH1_ChatMsgSurvivors("Ladder is open, take the valve up and open the next Green Door!");

	ZPOAncientH1_ReissueValveUse2("", caller, activator, 0.0);
}

static void ZPOAncientH1_ReissueValveUse2(const char[] output, int caller, int activator, float delay)
{
	int valve = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "valve1");

	if (valve == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find valve1 item_deliver!");
		return;
	}

	int useable = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_useable", "valve_useable2");

	if (useable == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find valve_useable2 trigger_useable!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID("valve1");
	NavBotZPSModInterface.SetObjectiveItemUseTarget(useable);
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(valve);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_ITEM);
}

/**
 * Phase: 10 - Go through Green Door 2
 * Summary: Go through Green Door 2.
 * Entity: trigger_once
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor passes through Green Door 2.
 */
static void ZPOAncientH1_ThroughGreenDoor2(const char[] output, int caller, int activator, float delay)
{
	int useable = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_useable", "valve_useable2");

	if (useable != INVALID_ENT_REFERENCE)
	{
		UnhookSingleEntityOutput(useable, "OnUsed", ZPOAncientH1_ReissueValveUse2);
	}

	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_once", "survivor_trigger2");

	// Already done by a player before this phase started.
	if (trigger == INVALID_ENT_REFERENCE)
	{
		ZPOAncientH1_TryExitDoor("", caller, activator, 0.0);
		return;
	}

	ZPOAncientH1_ChatMsgSurvivors("Green Door is open, go through!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 11 - Try exit door
 * Summary: Try the locked exit door button.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The locked button is used.
 */
static void ZPOAncientH1_TryExitDoor(const char[] output, int caller, int activator, float delay)
{
	int useable = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_useable", "valve_useable2");

	if (useable != INVALID_ENT_REFERENCE)
	{
		UnhookSingleEntityOutput(useable, "OnUsed", ZPOAncientH1_ReissueValveUse2);
	}

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "final_door_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find final_door_button func_button!");
		return;
	}

	HookSingleEntityOutput(button, "OnUseLocked", ZPOAncientH1_PushGenerator, true);

	ZPOAncientH1_ChatMsgSurvivors("Get to the exit door!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 12 - Push generator
 * Summary: Push the generator to the exit door.
 * Entity: trigger_multiple, path_track
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The generator reaches the end of its track; it may be refuelled while moving.
 */
static void ZPOAncientH1_PushGenerator(const char[] output, int caller, int activator, float delay)
{
	int pushTrigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_multiple", "generator_pushtrigger");

	if (pushTrigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find generator_pushtrigger trigger_multiple!");
		return;
	}

	int trackEnd = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "g_track13");

	if (trackEnd == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find g_track13 path_track!");
		return;
	}

	int counter = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "ggf_fuel_counter");

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find ggf_fuel_counter math_counter!");
		return;
	}

	HookSingleEntityOutput(trackEnd, "OnPass", ZPOAncientH1_Refuel, true);
	HookSingleEntityOutput(counter, "OnHitMax", ZPOAncientH1_OnFuelled, true);

	ZPOAncientH1_ChatMsgSurvivors("No power! Push the generator to the exit door!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(pushTrigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 13 - Refuel (humans only)
 * Summary: Wait for a human to fetch the fuel can and refuel the generator.
 * Entity: math_counter
 * Bot action: none (bots cannot carry and drop the fuel can reliably; refuelling needs +USE held)
 * Confirmation: The generator is full of fuel.
 */
static void ZPOAncientH1_Refuel(const char[] output, int caller, int activator, float delay)
{
	s_bGeneratorArrived = true;

	if (s_bFuelled)
	{
		ZPOAncientH1_GeneratorOn();
		return;
	}

	ZPOAncientH1_ChatMsgSurvivors("The generator is empty, get the fuel can from the storage room and fill it up!");

	NavBotZPSModInterface.ResetObjective();
}

// The generator can be refuelled while it is still being pushed.
static void ZPOAncientH1_OnFuelled(const char[] output, int caller, int activator, float delay)
{
	s_bFuelled = true;

	if (s_bGeneratorArrived)
	{
		ZPOAncientH1_GeneratorOn();
	}
}

/**
 * Phase: 14 - Generator on
 * Summary: Turn the generator on.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The generator button is pressed.
 */
static void ZPOAncientH1_GeneratorOn()
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "generator_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find generator_button func_button!");
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOAncientH1_OpenGate, true);

	ZPOAncientH1_ChatMsgSurvivors("Generator is full, turn it on!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 15 - Open gate
 * Summary: Press the gate button to start raising the gate.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The gate button is pressed in.
 */
static void ZPOAncientH1_OpenGate(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "final_door_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find final_door_button func_button!");
		return;
	}

	HookSingleEntityOutput(button, "OnIn", ZPOAncientH1_WaitForGate, true);

	ZPOAncientH1_ChatMsgSurvivors("Power is on, open the gate!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 16 - Wait for gate
 * Summary: Wait while the gate rises.
 * Entity: func_movelinear
 * Bot action: none
 * Confirmation: The gate is fully open.
 */
static void ZPOAncientH1_WaitForGate(const char[] output, int caller, int activator, float delay)
{
	int gate = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_movelinear", "final_door");

	if (gate == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find final_door func_movelinear!");
		return;
	}

	HookSingleEntityOutput(gate, "OnFullyOpen", ZPOAncientH1_EnterElevatorRoom, true);

	ZPOAncientH1_ChatMsgSurvivors("The gate is opening, hold here!");

	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 17 - Enter elevator room
 * Summary: Go through the gate to the elevator.
 * Entity: func_button
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: Every alive survivor is on the elevator side of the gate (polled).
 */
static void ZPOAncientH1_EnterElevatorRoom(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "call_elevator_button");

	// Already done by a player before this phase started.
	if (button == INVALID_ENT_REFERENCE)
	{
		ZPOAncientH1_EnterElevator("", caller, activator, 0.0);
		return;
	}

	ZPOAncientH1_ChatMsgSurvivors("Gate is open, everyone get to the elevator!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);

	s_bWaitingForSurvivorsInside = true;
}

/**
 * Phase: 18 - Close gate
 * Summary: Close the gate behind the survivors.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The gate button is pressed out.
 */
static void ZPOAncientH1_CloseGate()
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "final_door_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find final_door_button func_button!");
		return;
	}

	HookSingleEntityOutput(button, "OnOut", ZPOAncientH1_CallElevator, true);

	ZPOAncientH1_ChatMsgSurvivors("Everyone is in, close the gate!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 19 - Call elevator
 * Summary: Call the elevator.
 * Entity: func_button, logic_timer
 * Bot action: USE_BUTTON
 * Confirmation: The elevator arrives.
 */
static void ZPOAncientH1_CallElevator(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "call_elevator_button");

	// Already done by a player before this phase started.
	if (button == INVALID_ENT_REFERENCE)
	{
		ZPOAncientH1_EnterElevator("", caller, activator, 0.0);
		return;
	}

	int timer = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_timer", "timer_final_button");

	if (timer == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find timer_final_button logic_timer!");
		return;
	}

	HookSingleEntityOutput(timer, "OnTimer", ZPOAncientH1_EnterElevator, true);

	ZPOAncientH1_ChatMsgSurvivors("Call the elevator!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 20 - Enter elevator
 * Summary: Get into the elevator car.
 * Entity: trigger_multiple
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: Every alive survivor is inside the car (polled).
 */
static void ZPOAncientH1_EnterElevator(const char[] output, int caller, int activator, float delay)
{
	int car = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_multiple", "elevator_trigger");

	if (car == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find elevator_trigger trigger_multiple!");
		return;
	}

	ZPOAncientH1_ChatMsgSurvivors("Elevator is here, everyone get in!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(car);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);

	s_bWaitingForSurvivorsInCar = true;
}

/**
 * Phase: 21 - Close elevator doors
 * Summary: Close the elevator doors.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The door button is pressed.
 */
static void ZPOAncientH1_CloseElevatorDoors()
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "doors1_button2");

	// Already done by a player before this phase started.
	if (button == INVALID_ENT_REFERENCE)
	{
		ZPOAncientH1_RideElevator("", -1, -1, 0.0);
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOAncientH1_RideElevator, true);

	ZPOAncientH1_ChatMsgSurvivors("Everyone is in, close the doors!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 22 - Ride elevator
 * Summary: Stay in the elevator car while it rides to the top.
 * Entity: trigger_multiple
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The round ends.
 */
static void ZPOAncientH1_RideElevator(const char[] output, int caller, int activator, float delay)
{
	int car = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_multiple", "elevator_trigger");

	if (car == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_ancient_h1: Failed to find elevator_trigger trigger_multiple!");
		return;
	}

	ZPOAncientH1_ChatMsgSurvivors("Doors are closing, hold on!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(car);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}
