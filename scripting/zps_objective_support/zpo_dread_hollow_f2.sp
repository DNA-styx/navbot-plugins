/**
 * zpo_dread_hollow_f2.sp
 *
 * NavBot ZPS objective support module for the zpo_dread_hollow_f2 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.2.1
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

static const int BATTERY_BUTTON_HAMMERID = 104972;
static const int SLIDE_TRIGGER_HAMMERID = 104589;
static const int LADDER_TRIGGER_HAMMERID = 109126;
static const int PUMP_BUTTON_HAMMERIDS[] = { 106126, 108486, 108501, 108512, 108519, 108526, 108640 };

// Generator repairs, in the order the map asks for them.
static const char GENERATOR_RELAYS[][] = { "obj4_relay", "obj1_relay", "obj3_relay", "obj2_relay" };
static const char GENERATOR_BUTTONS[][] = { "gen_obj4", "gen_obj1", "gen_obj3", "gen_obj2" };
static const char GENERATOR_MESSAGES[][] = { "Flip the latch!", "Reboot the mainframe!", "Activate security!", "Turn the valve!" };

static int s_GeneratorStep;
static int s_PumpRef;

void ZPODreadHollowF2_Init()
{
	g_ThinkFunc = ZPODreadHollowF2_Think;
	s_GeneratorStep = 0;
	s_PumpRef = INVALID_ENT_REFERENCE;

	ZPODreadHollowF2_Survive();
}

void ZPODreadHollowF2_Think()
{
	// Left empty until a phase needs per-tick polling.
}

static void ZPODreadHollowF2_ChatMsgSurvivors(const char[] msg)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}
}

/**
 * Phase: 0 - Survive
 * Summary: Wait for the route out of the start area to open.
 * Entity: logic_relay
 * Bot action: none
 * Confirmation: The wall at the end of the start road breaks.
 */
static void ZPODreadHollowF2_Survive()
{
	ZPODreadHollowF2_ChatMsgSurvivors("Survive until a path opens!");

	int relay = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_relay", "pass_relay");

	if (relay == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the pass_relay logic_relay!");
		return;
	}

	HookSingleEntityOutput(relay, "OnTrigger", ZPODreadHollowF2_FindBattery, true);
}

/**
 * Phase: 1 - Find battery
 * Summary: Pick up the battery.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The battery is picked up.
 */
static void ZPODreadHollowF2_FindBattery(const char[] output, int caller, int activator, float delay)
{
	ZPODreadHollowF2_ChatMsgSurvivors("A path opened, find the battery!");

	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", BATTERY_BUTTON_HAMMERID);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the battery func_button! Hammer ID: %i", BATTERY_BUTTON_HAMMERID);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPODreadHollowF2_StartGenerator, true);
}

/**
 * Phase: 2 - Start generator
 * Summary: Pull the generator lever.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The lever is pulled.
 */
static void ZPODreadHollowF2_StartGenerator(const char[] output, int caller, int activator, float delay)
{
	ZPODreadHollowF2_ChatMsgSurvivors("Battery found, start the generator!");

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "gen_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the gen_button func_button!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPODreadHollowF2_GuardGenerator, true);
}

/**
 * Phase: 3 - Guard generator
 * Summary: Guard the generator room until the next repair is needed. Runs before each repair.
 * Entity: logic_relay
 * Bot action: MOVETO
 * Confirmation: The generator asks for the repair.
 */
static void ZPODreadHollowF2_GuardGenerator(const char[] output, int caller, int activator, float delay)
{
	ZPODreadHollowF2_ChatMsgSurvivors("Guard the generator!");

	int relay = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_relay", GENERATOR_RELAYS[s_GeneratorStep]);

	if (relay == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the %s logic_relay!", GENERATOR_RELAYS[s_GeneratorStep]);
		return;
	}

	float room[3] = { 2508.8, 4931.6, -303.9 };

	CanAllBotsReachGoal(room);
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(room);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(relay, "OnTrigger", ZPODreadHollowF2_RepairGenerator, true);
}

/**
 * Phase: 4 - Repair generator
 * Summary: Press the repair button the generator asks for. Runs once per repair.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The repair button is pressed.
 */
static void ZPODreadHollowF2_RepairGenerator(const char[] output, int caller, int activator, float delay)
{
	ZPODreadHollowF2_ChatMsgSurvivors(GENERATOR_MESSAGES[s_GeneratorStep]);

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", GENERATOR_BUTTONS[s_GeneratorStep]);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the %s func_button!", GENERATOR_BUTTONS[s_GeneratorStep]);
		return;
	}

	s_GeneratorStep++;

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);

	if (s_GeneratorStep < sizeof(GENERATOR_BUTTONS))
	{
		HookSingleEntityOutput(button, "OnPressed", ZPODreadHollowF2_GuardGenerator, true);
	}
	else
	{
		HookSingleEntityOutput(button, "OnPressed", ZPODreadHollowF2_WaitForPower, true);
	}
}

/**
 * Phase: 5 - Wait for power
 * Summary: Guard the security door until the generator reaches full power.
 * Entity: func_button / logic_relay
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The generator reaches full power.
 */
static void ZPODreadHollowF2_WaitForPower(const char[] output, int caller, int activator, float delay)
{
	ZPODreadHollowF2_ChatMsgSurvivors("Defend the security door until the power is on!");

	int relay = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_relay", "gen_final_relay");

	if (relay == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the gen_final_relay logic_relay!");
		return;
	}

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "sec_door_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the sec_door_button func_button!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(relay, "OnTrigger", ZPODreadHollowF2_OpenSecurityDoor, true);
}

/**
 * Phase: 6 - Open security door
 * Summary: Open the security door. Skipped if it is already open or broken.
 * Entity: func_button / func_door
 * Bot action: USE_BUTTON
 * Confirmation: The door starts to open, or breaks.
 */
static void ZPODreadHollowF2_OpenSecurityDoor(const char[] output, int caller, int activator, float delay)
{
	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "gen_security_door");

	// m_toggle_state: 0 = open, 1 = closed, 2 = opening, 3 = closing.
	if (door == INVALID_ENT_REFERENCE || GetEntProp(door, Prop_Data, "m_toggle_state") % 2 == 0)
	{
		ZPODreadHollowF2_PressGraveyardButton(output, caller, activator, delay);
		return;
	}

	ZPODreadHollowF2_ChatMsgSurvivors("The power is on, open the security door!");

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "sec_door_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the sec_door_button func_button!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(door, "OnOpen", ZPODreadHollowF2_PressGraveyardButton, true);
	HookSingleEntityOutput(door, "OnBreak", ZPODreadHollowF2_PressGraveyardButton, true);
}

/**
 * Phase: 7 - Press graveyard button
 * Summary: Open the graveyard gates.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The graveyard button is pressed.
 */
static void ZPODreadHollowF2_PressGraveyardButton(const char[] output, int caller, int activator, float delay)
{
	ZPODreadHollowF2_ChatMsgSurvivors("Open the graveyard gate!");

	// Only one of the two door outputs may start this phase.
	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "gen_security_door");

	if (door != INVALID_ENT_REFERENCE)
	{
		UnhookSingleEntityOutput(door, "OnOpen", ZPODreadHollowF2_PressGraveyardButton);
		UnhookSingleEntityOutput(door, "OnBreak", ZPODreadHollowF2_PressGraveyardButton);
	}

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "graveyard_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the graveyard_button func_button!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPODreadHollowF2_FindSlide, true);
}

/**
 * Phase: 8 - Find slide
 * Summary: Cross the graveyard and go down the vent slide.
 * Entity: trigger_once
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor reaches the bottom of the slide.
 */
static void ZPODreadHollowF2_FindSlide(const char[] output, int caller, int activator, float delay)
{
	ZPODreadHollowF2_ChatMsgSurvivors("The gate is opening, cross the graveyard and find a way down!");

	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", SLIDE_TRIGGER_HAMMERID);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the slide trigger_once! Hammer ID: %i", SLIDE_TRIGGER_HAMMERID);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(trigger, "OnStartTouch", ZPODreadHollowF2_ClimbLadder, true);
}

/**
 * Phase: 9 - Climb ladder
 * Summary: Cross the lower pump room and climb the ladder.
 * Entity: trigger_once
 * Bot action: MOVETO
 * Confirmation: A survivor reaches the top of the ladder.
 */
static void ZPODreadHollowF2_ClimbLadder(const char[] output, int caller, int activator, float delay)
{
	ZPODreadHollowF2_ChatMsgSurvivors("Get to the ladder!");

	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", LADDER_TRIGGER_HAMMERID);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the ladder trigger_once! Hammer ID: %i", LADDER_TRIGGER_HAMMERID);
		return;
	}

	float ladder[3] = { -850.0, 7590.0, -128.0 };

	CanAllBotsReachGoal(ladder);
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(ladder);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(trigger, "OnStartTouch", ZPODreadHollowF2_ShutOffPumps, true);
}

/**
 * Phase: 10 - Shut off pumps
 * Summary: Press the pump buttons one at a time.
 * Entity: func_button / logic_relay
 * Bot action: USE_BUTTON
 * Confirmation: Enough pumps are off.
 */
static void ZPODreadHollowF2_ShutOffPumps(const char[] output, int caller, int activator, float delay)
{
	ZPODreadHollowF2_ChatMsgSurvivors("Shut off the pumps!");

	int relay = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_relay", "pump_relay");

	if (relay == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the pump_relay logic_relay!");
		return;
	}

	HookSingleEntityOutput(relay, "OnTrigger", ZPODreadHollowF2_WaitForWater, true);

	for (int i = 0; i < sizeof(PUMP_BUTTON_HAMMERIDS); i++)
	{
		int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", PUMP_BUTTON_HAMMERIDS[i]);

		if (button == INVALID_ENT_REFERENCE)
		{
			LogError("zpo_dread_hollow_f2: Failed to find a pump func_button! Hammer ID: %i", PUMP_BUTTON_HAMMERIDS[i]);
			continue;
		}

		HookSingleEntityOutput(button, "OnPressed", ZPODreadHollowF2_OnPumpPressed, true);
	}

	ZPODreadHollowF2_NextPump(caller);
}

static void ZPODreadHollowF2_OnPumpPressed(const char[] output, int caller, int activator, float delay)
{
	if (EntRefToEntIndex(s_PumpRef) == caller)
	{
		ZPODreadHollowF2_NextPump(caller);
	}
}

// Sends the bots to the running pump nearest to the given entity.
static void ZPODreadHollowF2_NextPump(int from)
{
	float origin[3];
	GetEntPropVector(from, Prop_Data, "m_vecAbsOrigin", origin);

	int nearest = INVALID_ENT_REFERENCE;
	float nearestDistance;

	for (int i = 0; i < sizeof(PUMP_BUTTON_HAMMERIDS); i++)
	{
		int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", PUMP_BUTTON_HAMMERIDS[i]);

		// The button being pressed right now is not locked yet.
		if (button == INVALID_ENT_REFERENCE || button == from || GetEntProp(button, Prop_Data, "m_bLocked") != 0)
		{
			continue;
		}

		float position[3];
		GetEntPropVector(button, Prop_Data, "m_vecAbsOrigin", position);
		float distance = GetVectorDistance(origin, position);

		if (nearest == INVALID_ENT_REFERENCE || distance < nearestDistance)
		{
			nearest = button;
			nearestDistance = distance;
		}
	}

	if (nearest == INVALID_ENT_REFERENCE)
	{
		return;
	}

	s_PumpRef = EntIndexToEntRef(nearest);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(nearest);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 11 - Wait for water
 * Summary: Survive until the water has risen.
 * Entity: func_water_analog
 * Bot action: none
 * Confirmation: The water reaches its full height.
 */
static void ZPODreadHollowF2_WaitForWater(const char[] output, int caller, int activator, float delay)
{
	ZPODreadHollowF2_ChatMsgSurvivors("The pumps are off, survive until the water rises!");

	s_PumpRef = INVALID_ENT_REFERENCE;

	int water = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_water_analog", "water_move");

	if (water == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the water_move func_water_analog!");
		return;
	}

	// ResetObjective alone does not change the bot behavior, set NONE first.
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
	HookSingleEntityOutput(water, "OnFullyOpen", ZPODreadHollowF2_Escape, true);
}

/**
 * Phase: 12 - Escape
 * Summary: Swim across and reach the escape.
 * Entity: trigger_escape
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The survivors escape and the round ends.
 */
static void ZPODreadHollowF2_Escape(const char[] output, int caller, int activator, float delay)
{
	ZPODreadHollowF2_ChatMsgSurvivors("Swim across the water and ESCAPE!");

	int trigger = FindEntityByClassname(INVALID_ENT_REFERENCE, "trigger_escape");

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_dread_hollow_f2: Failed to find the trigger_escape!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}
