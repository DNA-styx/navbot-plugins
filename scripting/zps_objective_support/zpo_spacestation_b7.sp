/**
 * zpo_spacestation_b7.sp
 *
 * NavBot ZPS objective support module for the zpo_spacestation_b7 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.3.3
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

void ZPOSpacestationB7_Init()
{
	g_ThinkFunc = ZPOSpacestationB7_Think;

	ZPOSpacestationB7_Start();
}

void ZPOSpacestationB7_Think()
{
}

static void ZPOSpacestationB7_ChatMsgSurvivors(const char[] msg)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}
}

// Returns true once a func_door has finished opening.
static bool ZPOSpacestationB7_IsDoorOpen(int door)
{
	return GetEntProp(door, Prop_Data, "m_toggle_state") == 0;
}

/**
 * Phase: 0 - Start
 * Summary: Move to the start trigger.
 * Entity: trigger_once
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor touches the trigger.
 */
static void ZPOSpacestationB7_Start()
{
	const int hammerid = 28305;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", hammerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find the start trigger_once! Hammer ID: %i", hammerid);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(trigger, "OnStartTouch", ZPOSpacestationB7_Door0, true);
}

/**
 * Phase: 1 - Door 0
 * Summary: Open Door 0.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: Door 0 is fully open.
 */
static void ZPOSpacestationB7_Door0(const char[] output, int caller, int activator, float delay)
{
	const int doorid = 1337;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", doorid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find Door 0 func_door! Hammer ID: %i", doorid);
		return;
	}

	const int buttonid = 1340;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find Door 0 func_button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOSpacestationB7_ChatMsgSurvivors("Open Door 0!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(door, "OnFullyOpen", ZPOSpacestationB7_Door3, true);
}

/**
 * Phase: 2 - Door 3
 * Summary: Open Door 3.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: Door 3 is fully open.
 */
static void ZPOSpacestationB7_Door3(const char[] output, int caller, int activator, float delay)
{
	const int doorid = 952;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", doorid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find Door 3 func_door! Hammer ID: %i", doorid);
		return;
	}

	const int buttonid = 954;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find Door 3 func_button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOSpacestationB7_ChatMsgSurvivors("Open Door 3!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(door, "OnFullyOpen", ZPOSpacestationB7_Door5, true);
}

/**
 * Phase: 3 - Door 5
 * Summary: Pull the Door 5 lever.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: Door 5 is fully open.
 */
static void ZPOSpacestationB7_Door5(const char[] output, int caller, int activator, float delay)
{
	const int doorid = 999;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", doorid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find Door 5 func_door! Hammer ID: %i", doorid);
		return;
	}

	if (ZPOSpacestationB7_IsDoorOpen(door))
	{
		ZPOSpacestationB7_RestorePower("", door, -1, 0.0);
		return;
	}

	const int buttonid = 1022;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find Door 5 func_button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOSpacestationB7_ChatMsgSurvivors("Pull the Door 5 lever!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(door, "OnFullyOpen", ZPOSpacestationB7_RestorePower, true);
}

/**
 * Phase: 4 - Restore power
 * Summary: Power the ship up.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The power button is pressed.
 */
static void ZPOSpacestationB7_RestorePower(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 1161;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find the power func_button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOSpacestationB7_ChatMsgSurvivors("Power the ship up!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOSpacestationB7_Door6, true);
}

/**
 * Phase: 5 - Door 6
 * Summary: Meet at Door 6.
 * Entity: func_door
 * Bot action: MOVETO
 * Confirmation: Door 6 is fully open.
 */
static void ZPOSpacestationB7_Door6(const char[] output, int caller, int activator, float delay)
{
	const int doorid = 1013;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", doorid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find Door 6 func_door! Hammer ID: %i", doorid);
		return;
	}

	float goal[3] = { 3119.1, 805.5, 80.0 };
	CanAllBotsReachGoal(goal);

	ZPOSpacestationB7_ChatMsgSurvivors("Meet at Door 6!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(door, "OnFullyOpen", ZPOSpacestationB7_LaserDoor, true);
}

/**
 * Phase: 6 - Laser door
 * Summary: Open the laser door.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The laser door is fully open.
 */
static void ZPOSpacestationB7_LaserDoor(const char[] output, int caller, int activator, float delay)
{
	const int doorid = 1146;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", doorid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find the laser door func_door! Hammer ID: %i", doorid);
		return;
	}

	const int buttonid = 1144;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find the laser door func_button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOSpacestationB7_ChatMsgSurvivors("Open the laser door!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(door, "OnFullyOpen", ZPOSpacestationB7_EscapePod, true);
}

/**
 * Phase: 7 - Escape pod
 * Summary: Start the escape pod.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The pod button is pressed.
 */
static void ZPOSpacestationB7_EscapePod(const char[] output, int caller, int activator, float delay)
{
	const int shipdoorid = 1190;
	int shipdoor = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", shipdoorid);

	if (shipdoor == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find the escape ship func_door! Hammer ID: %i", shipdoorid);
		return;
	}

	const int buttonid = 1227;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find the escape pod func_button! Hammer ID: %i", buttonid);
		return;
	}

	// The ship door opens when the hold ends, whoever pressed the pod button.
	HookSingleEntityOutput(shipdoor, "OnOpen", ZPOSpacestationB7_Launch, true);

	ZPOSpacestationB7_ChatMsgSurvivors("Start the escape pod!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOSpacestationB7_HoldPod, true);
}

/**
 * Phase: 8 - Hold the pod
 * Summary: Hold at the escape pod for 2 minutes.
 * Entity: prop_dynamic
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The escape ship door opens.
 */
static void ZPOSpacestationB7_HoldPod(const char[] output, int caller, int activator, float delay)
{
	const int propid = 1229;
	int prop = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_dynamic", propid);

	if (prop == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find the escape pod keypad prop_dynamic! Hammer ID: %i", propid);
		return;
	}

	ZPOSpacestationB7_ChatMsgSurvivors("Hold the escape pod for 2 minutes!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(prop);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 9 - Launch
 * Summary: Launch the escape pod.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The round ends.
 */
static void ZPOSpacestationB7_Launch(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 1646;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacestation_b7: Failed to find the launch func_button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOSpacestationB7_ChatMsgSurvivors("Launch the escape pod!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}
