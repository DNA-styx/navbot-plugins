/**
 * zpo_darkcult_v28.sp
 *
 * NavBot ZPS objective support module for the zpo_darkcult_v28 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.16.1
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

static const char s_KeyTriggers[][] = { "tk1", "tk2", "tk3", "tk4", "tk5" };
static const char s_Totems[][] = { "totem1", "totem2", "totem3" };
static const char s_Shields[][] = { "s1", "s2", "s3" };
static int s_LibraryDoorsOpen;
static const int s_PlankIDs[] = { 5338740, 5338743, 5338746, 5322205, 5322208 };

// Key spots searched in order, nearest first from the start trigger.
static const char s_KeySpots[][] = { "b5", "b4", "b3", "b2", "b1" };
static bool s_SearchingKeys;
static int s_KeySpotIndex;
static float s_NextKeyCheck;

void ZPODarkcultV28_Init()
{
	g_ThinkFunc = ZPODarkcultV28_Think;

	s_SearchingKeys = false;

	ZPODarkcultV28_Start();
	ZPODarkcultV28_WaitForRadio();
}

void ZPODarkcultV28_Think()
{
	if (!s_SearchingKeys || GetGameTime() < s_NextKeyCheck)
	{
		return;
	}

	s_NextKeyCheck = GetGameTime() + 0.5;

	int spot = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "info_beacon", s_KeySpots[s_KeySpotIndex]);

	if (spot == INVALID_ENT_REFERENCE || ZPODarkcultV28_IsSurvivorBotNear(spot, 120.0))
	{
		s_KeySpotIndex = (s_KeySpotIndex + 1) % sizeof(s_KeySpots);
		ZPODarkcultV28_SearchKeySpot();
	}
}

static void ZPODarkcultV28_ChatMsgSurvivors(const char[] msg)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}
}

// Returns true once a totem shield has finished lowering.
static bool ZPODarkcultV28_IsShieldOpen(int shield)
{
	float origin[3], open[3];
	GetEntPropVector(shield, Prop_Data, "m_vecOrigin", origin);
	GetEntPropVector(shield, Prop_Data, "m_vecPosition2", open);

	return GetVectorDistance(origin, open) < 1.0;
}

// Returns true if an alive survivor bot is within range of the entity.
static bool ZPODarkcultV28_IsSurvivorBotNear(int entity, float range)
{
	float target[3], pos[3];
	GetEntPropVector(entity, Prop_Data, "m_vecAbsOrigin", target);

	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client) || !IsFakeClient(client) || !IsPlayerAlive(client) || GetClientTeam(client) != 2)
		{
			continue;
		}

		GetClientAbsOrigin(client, pos);

		if (GetVectorDistance(pos, target) <= range)
		{
			return true;
		}
	}

	return false;
}

// Sends the bots to the current key spot; Think() moves them on once one
// arrives.
static void ZPODarkcultV28_SearchKeySpot()
{
	int spot = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "info_beacon", s_KeySpots[s_KeySpotIndex]);

	if (spot == INVALID_ENT_REFERENCE)
	{
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(spot);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 0 - Start
 * Summary: Move to the start trigger.
 * Entity: trigger_multiple, logic_case
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The map picks the key location.
 */
static void ZPODarkcultV28_Start()
{
	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_multiple", "trigger_key");

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find trigger_multiple! Name: trigger_key");
		return;
	}

	int logic = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_case", "logic_key");

	if (logic == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find logic_case! Name: logic_key");
		return;
	}

	HookSingleEntityOutput(logic, "OnCase01", ZPODarkcultV28_FindKeys, true);
	HookSingleEntityOutput(logic, "OnCase02", ZPODarkcultV28_FindKeys, true);
	HookSingleEntityOutput(logic, "OnCase03", ZPODarkcultV28_FindKeys, true);
	HookSingleEntityOutput(logic, "OnCase04", ZPODarkcultV28_FindKeys, true);
	HookSingleEntityOutput(logic, "OnCase05", ZPODarkcultV28_FindKeys, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 1 - Find the keys
 * Summary: Search the key spots one at a time.
 * Entity: info_beacon, trigger_multiple
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor touches the key trigger the map picked.
 */
static void ZPODarkcultV28_FindKeys(const char[] output, int caller, int activator, float delay)
{
	// OnCase01..OnCase05 enable tk1..tk5; only used to detect the find.
	int index = StringToInt(output[6]) - 1;

	if (index < 0 || index >= sizeof(s_KeyTriggers))
	{
		LogError("zpo_darkcult_v28: Unexpected logic_key output! Output: %s", output);
		return;
	}

	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_multiple", s_KeyTriggers[index]);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find trigger_multiple! Name: %s", s_KeyTriggers[index]);
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Find the keys!");

	HookSingleEntityOutput(trigger, "OnStartTouchAll", ZPODarkcultV28_OpenDoor, true);

	s_KeySpotIndex = 0;
	s_NextKeyCheck = 0.0;
	s_SearchingKeys = true;
	ZPODarkcultV28_SearchKeySpot();
}

/**
 * Phase: 1.1 - Open the door
 * Summary: Open the door the keys unlock.
 * Entity: prop_door_rotating
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The door opens.
 */
static void ZPODarkcultV28_OpenDoor(const char[] output, int caller, int activator, float delay)
{
	s_SearchingKeys = false;

	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "prop_door_rotating", "doorkey1");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find prop_door_rotating! Name: doorkey1");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Keys found! Open the door!");

	HookSingleEntityOutput(door, "OnOpen", ZPODarkcultV28_StartHack, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(door);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 2 - Start the hack
 * Summary: Press the computer button.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The computer button is pressed.
 */
static void ZPODarkcultV28_StartHack(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "button0");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_button! Name: button0");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Start the hack on the computer!");

	HookSingleEntityOutput(button, "OnPressed", ZPODarkcultV28_DefendHack, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 3 - Defend the hack
 * Summary: Guard the computer until the hack ends.
 * Entity: math_counter
 * Bot action: MOVETO
 * Confirmation: The hack countdown ends.
 */
static void ZPODarkcultV28_DefendHack(const char[] output, int caller, int activator, float delay)
{
	int counter = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "tally_01");

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find math_counter! Name: tally_01");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Hack in progress! Defend the computer and the generator!");

	HookSingleEntityOutput(counter, "OnHitMin", ZPODarkcultV28_PullLever, true);

	float goal[3] = { -331.4, 4.6, 218.0 };
	CanAllBotsReachGoal(goal);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
}

/**
 * Phase: 4 - Pull the lever
 * Summary: Pull the lever to open the door.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The lever is pulled.
 */
static void ZPODarkcultV28_PullLever(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "buttonlever");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_button! Name: buttonlever");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Door hacked! Pull the lever!");

	HookSingleEntityOutput(button, "OnPressed", ZPODarkcultV28_HiddenMechanism, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 5 - Hidden mechanism
 * Summary: Press the button behind the door.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The button is pressed.
 */
static void ZPODarkcultV28_HiddenMechanism(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "button2");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_button! Name: button2");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("The door is open! Find the hidden mechanism!");

	HookSingleEntityOutput(button, "OnPressed", ZPODarkcultV28_CallLift, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 6 - Call the lift
 * Summary: Press the lift button.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The lift button is pressed.
 */
static void ZPODarkcultV28_CallLift(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "button1");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_button! Name: button1");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("A hidden mechanism activated! Use the lift button!");

	HookSingleEntityOutput(button, "OnPressed", ZPODarkcultV28_RideLift, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 7 - Ride the lift
 * Summary: Take the lift down to the basement.
 * Entity: func_movelinear
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The lift reaches the bottom.
 */
static void ZPODarkcultV28_RideLift(const char[] output, int caller, int activator, float delay)
{
	int lift = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_movelinear", "ele1");

	if (lift == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_movelinear! Name: ele1");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("The lift is open! Go down!");

	HookSingleEntityOutput(lift, "OnFullyOpen", ZPODarkcultV28_LibraryLever1, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(lift);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 8 - Library lever 1
 * Summary: Pull the lever for the second library doors.
 * Entity: func_rot_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: Both doors are fully open.
 */
static void ZPODarkcultV28_LibraryLever1(const char[] output, int caller, int activator, float delay)
{
	const int leverid = 5189897;
	int lever = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_rot_button", leverid);

	if (lever == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_rot_button! Hammer ID: %i", leverid);
		return;
	}

	s_LibraryDoorsOpen = 0;
	int count = 0;
	int door = INVALID_ENT_REFERENCE;

	while ((door = FindNamedEntityOfClassname(door, "func_door", "doorlibrary2")) != INVALID_ENT_REFERENCE)
	{
		HookSingleEntityOutput(door, "OnFullyOpen", ZPODarkcultV28_LibraryDoorOpen, true);
		count++;
	}

	if (count == 0)
	{
		LogError("zpo_darkcult_v28: Failed to find func_door! Name: doorlibrary2");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Pull the library lever!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(lever);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

// Counts the second library doors as they finish opening; the next phase
// starts once both are fully open.
static void ZPODarkcultV28_LibraryDoorOpen(const char[] output, int caller, int activator, float delay)
{
	if (++s_LibraryDoorsOpen < 2)
	{
		return;
	}

	ZPODarkcultV28_LibraryLever2();
}

/**
 * Phase: 9 - Library lever 2
 * Summary: Pull the lever for the third library door.
 * Entity: func_rot_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The door is fully open.
 */
static void ZPODarkcultV28_LibraryLever2()
{
	const int leverid = 5193995;
	int lever = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_rot_button", leverid);

	if (lever == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_rot_button! Hammer ID: %i", leverid);
		return;
	}

	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "doorlibrary3");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_door! Name: doorlibrary3");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Pull the next library lever!");

	HookSingleEntityOutput(door, "OnFullyOpen", ZPODarkcultV28_RitualLevers, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(lever);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 10 - Ritual lever 1
 * Summary: Pull the first ritual lever.
 * Entity: func_rot_button, filter_activator_team
 * Bot action: USE_BUTTON
 * Confirmation: The lever opens the first two totem shields.
 */
static void ZPODarkcultV28_RitualLevers(const char[] output, int caller, int activator, float delay)
{
	const int leverid = 5163831;
	int lever = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_rot_button", leverid);

	if (lever == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_rot_button! Hammer ID: %i", leverid);
		return;
	}

	const int filterid = 5166539;
	int filter = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "filter_activator_team", filterid);

	if (filter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find filter_activator_team! Hammer ID: %i", filterid);
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Stop the ritual! Pull the levers!");

	HookSingleEntityOutput(filter, "OnPass", ZPODarkcultV28_RitualLever2, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(lever);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 11 - Ritual lever 2
 * Summary: Pull the second ritual lever.
 * Entity: func_rot_button, func_movelinear
 * Bot action: USE_BUTTON
 * Confirmation: The last totem shield is fully open.
 */
static void ZPODarkcultV28_RitualLever2(const char[] output, int caller, int activator, float delay)
{
	const int leverid = 5163999;
	int lever = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_rot_button", leverid);

	if (lever == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_rot_button! Hammer ID: %i", leverid);
		return;
	}

	int shield = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_movelinear", "s3");

	if (shield == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_movelinear! Name: s3");
		return;
	}

	if (ZPODarkcultV28_IsShieldOpen(shield))
	{
		ZPODarkcultV28_TotemDoor("", shield, INVALID_ENT_REFERENCE, 0.0);
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Pull the last ritual lever!");

	HookSingleEntityOutput(shield, "OnFullyOpen", ZPODarkcultV28_TotemDoor, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(lever);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 12 - Totem door
 * Summary: Pull the lever for the door to the totems.
 * Entity: func_rot_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The door is fully open; skipped if it already is.
 */
static void ZPODarkcultV28_TotemDoor(const char[] output, int caller, int activator, float delay)
{
	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "doorlibrary");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_door! Name: doorlibrary");
		return;
	}

	// m_toggle_state 0 is TS_AT_TOP: the door has finished opening.
	if (GetEntProp(door, Prop_Data, "m_toggle_state") == 0)
	{
		ZPODarkcultV28_DestroyTotems("", door, INVALID_ENT_REFERENCE, 0.0);
		return;
	}

	const int leverid = 5185946;
	int lever = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_rot_button", leverid);

	if (lever == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_rot_button! Hammer ID: %i", leverid);
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Open the door to the totems!");

	HookSingleEntityOutput(door, "OnFullyOpen", ZPODarkcultV28_DestroyTotems, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(lever);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 13 - Destroy the totems
 * Summary: Destroy the totems one at a time.
 * Entity: func_breakable, func_movelinear, math_counter
 * Bot action: DESTROY_ENTITY
 * Confirmation: The ritual counter reaches its maximum.
 */
static void ZPODarkcultV28_DestroyTotems(const char[] output, int caller, int activator, float delay)
{
	int counter = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "demon_math");

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find math_counter! Name: demon_math");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Destroy the totems!");

	HookSingleEntityOutput(counter, "OnHitMax", ZPODarkcultV28_BreakPlanks, true);

	ZPODarkcultV28_TargetNextTotem("", INVALID_ENT_REFERENCE, INVALID_ENT_REFERENCE, 0.0);
}

// Targets the next remaining totem whose shield is open; each totem's OnBreak
// and each closed shield's OnFullyOpen calls this again. With no totem to
// target, bots roam until a shield opens.
static void ZPODarkcultV28_TargetNextTotem(const char[] output, int caller, int activator, float delay)
{
	for (int i = 0; i < sizeof(s_Totems); i++)
	{
		int totem = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_breakable", s_Totems[i]);

		if (totem == INVALID_ENT_REFERENCE || totem == caller)
		{
			continue;
		}

		int shield = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_movelinear", s_Shields[i]);

		if (shield != INVALID_ENT_REFERENCE && !ZPODarkcultV28_IsShieldOpen(shield))
		{
			HookSingleEntityOutput(shield, "OnFullyOpen", ZPODarkcultV28_TargetNextTotem, true);
			continue;
		}

		HookSingleEntityOutput(totem, "OnBreak", ZPODarkcultV28_TargetNextTotem, true);

		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveGenericTargetEntity(totem);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
		return;
	}

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 13.1 - Break the planks
 * Summary: Break the planks on the way to the bridge lever.
 * Entity: func_breakable
 * Bot action: DESTROY_ENTITY
 * Confirmation: The last plank breaks.
 */
static void ZPODarkcultV28_BreakPlanks(const char[] output, int caller, int activator, float delay)
{
	ZPODarkcultV28_ChatMsgSurvivors("The ritual has been stopped! Break the planks!");

	ZPODarkcultV28_TargetNextPlank("", INVALID_ENT_REFERENCE, INVALID_ENT_REFERENCE, 0.0);
}

// Targets the next remaining plank in route order; each plank's OnBreak calls
// this again. Starts the bridge lever phase once none are left.
static void ZPODarkcultV28_TargetNextPlank(const char[] output, int caller, int activator, float delay)
{
	for (int i = 0; i < sizeof(s_PlankIDs); i++)
	{
		int plank = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", s_PlankIDs[i]);

		if (plank == INVALID_ENT_REFERENCE || plank == caller)
		{
			continue;
		}

		HookSingleEntityOutput(plank, "OnBreak", ZPODarkcultV28_TargetNextPlank, true);

		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveGenericTargetEntity(plank);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
		return;
	}

	ZPODarkcultV28_BridgeLever();
}

/**
 * Phase: 14 - Bridge lever
 * Summary: Pull the lever to move the bridge.
 * Entity: func_rot_button, func_movelinear
 * Bot action: USE_BUTTON
 * Confirmation: The bridge has finished moving.
 */
static void ZPODarkcultV28_BridgeLever()
{
	int lever = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_rot_button", "bridgelever");

	if (lever == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_rot_button! Name: bridgelever");
		return;
	}

	int bridge = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_movelinear", "underway");

	if (bridge == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_movelinear! Name: underway");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Pull the bridge lever!");

	HookSingleEntityOutput(bridge, "OnFullyOpen", ZPODarkcultV28_ExitDoor, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(lever);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 15 - Exit door
 * Summary: Press the button to open the exit door.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The exit door is fully open.
 */
static void ZPODarkcultV28_ExitDoor(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 5145291;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_button! Hammer ID: %i", buttonid);
		return;
	}

	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "doorexit");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_door! Name: doorexit");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("Cross the bridge and open the exit door!");

	HookSingleEntityOutput(door, "OnFullyOpen", ZPODarkcultV28_CallRescue, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 16 - Call for rescue
 * Summary: Use the radio.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The radio is used; the escape phase is hooked from Init().
 */
static void ZPODarkcultV28_CallRescue(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "buttonradio");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_button! Name: buttonradio");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("The exit is open! Use the radio!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

// Hooked from Init(): humans may reach the radio without the module's phases.
static void ZPODarkcultV28_WaitForRadio()
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "buttonradio");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find func_button! Name: buttonradio");
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPODarkcultV28_Escape, true);
}

/**
 * Phase: 17 - Escape
 * Summary: Get to the truck.
 * Entity: trigger_escape
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The round ends.
 */
static void ZPODarkcultV28_Escape(const char[] output, int caller, int activator, float delay)
{
	int escape = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_escape", "escape");

	if (escape == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_darkcult_v28: Failed to find trigger_escape! Name: escape");
		return;
	}

	ZPODarkcultV28_ChatMsgSurvivors("A truck is coming! Get to the escape point!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(escape);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}
