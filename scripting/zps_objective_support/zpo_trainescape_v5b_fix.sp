/**
 * zpo_trainescape_v5b_fix.sp
 *
 * NavBot ZPS objective support module for the zpo_trainescape_v5b_fix map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.7.0
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

static const int GENERATOR_BUTTON_HAMMERID = 10533;
static const int ROCKWALL_PROP_HAMMERID = 11026;
static const int CALL_BUTTON_HAMMERID = 11208;
static const int BASE_TRIGGER_HAMMERID = 11789;

void ZPOTrainescape_Init()
{
	g_ThinkFunc = ZPOTrainescape_Think;

	ZPOTrainescape_StartGenerator();
}

void ZPOTrainescape_Think()
{
	// Left empty until a phase needs per-tick polling.
}

static void ZPOTrainescape_ChatMsgSurvivors(const char[] msg)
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
 * Phase: 0 - Start generator
 * Summary: Press the generator button.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The generator button is pressed.
 */
static void ZPOTrainescape_StartGenerator()
{
	ZPOTrainescape_ChatMsgSurvivors("Get to the sewers!");

	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", GENERATOR_BUTTON_HAMMERID);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_trainescape_v5b_fix: Failed to find the generator func_button! Hammer ID: %i", GENERATOR_BUTTON_HAMMERID);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOTrainescape_PullLever, true);
}

/**
 * Phase: 1 - Pull lever
 * Summary: Pull the garage lever.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The lever is pressed.
 */
static void ZPOTrainescape_PullLever(const char[] output, int caller, int activator, float delay)
{
	ZPOTrainescape_ChatMsgSurvivors("The generator is on, pull the lever in the garage!");

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "switch_door");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_trainescape_v5b_fix: Failed to find the switch_door func_button!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOTrainescape_PushC4, true);
}

/**
 * Phase: 2 - Push C4
 * Summary: Push the C4 barrels along the track to the rock wall.
 * Entity: trigger_multiple / path_track
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The barrels reach the end of the track.
 */
static void ZPOTrainescape_PushC4(const char[] output, int caller, int activator, float delay)
{
	ZPOTrainescape_ChatMsgSurvivors("Find the cave!");

	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_multiple", "C4T");

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_trainescape_v5b_fix: Failed to find the C4T trigger_multiple!");
		return;
	}

	int track = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "C12");

	if (track == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_trainescape_v5b_fix: Failed to find the C12 path_track!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(track, "OnPass", ZPOTrainescape_TakeCover, true);
}

/**
 * Phase: 3 - Take cover
 * Summary: Move clear of the explosion.
 * Entity: prop_dynamic
 * Bot action: MOVETO
 * Confirmation: The rock wall props break.
 */
static void ZPOTrainescape_TakeCover(const char[] output, int caller, int activator, float delay)
{
	ZPOTrainescape_ChatMsgSurvivors("Take cover, the barrels are about to explode!");

	int prop = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_dynamic", ROCKWALL_PROP_HAMMERID);

	if (prop == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_trainescape_v5b_fix: Failed to find the rock wall prop_dynamic! Hammer ID: %i", ROCKWALL_PROP_HAMMERID);
		return;
	}

	float cover[3] = { 1341.3, 1186.2, 91.7 };

	CanAllBotsReachGoal(cover);
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(cover);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(prop, "OnBreak", ZPOTrainescape_PressCallButton, true);
}

/**
 * Phase: 4 - Press call button
 * Summary: Press the call button.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The call button is pressed.
 */
static void ZPOTrainescape_PressCallButton(const char[] output, int caller, int activator, float delay)
{
	ZPOTrainescape_ChatMsgSurvivors("Get out of the cave!");

	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", CALL_BUTTON_HAMMERID);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_trainescape_v5b_fix: Failed to find the call func_button! Hammer ID: %i", CALL_BUTTON_HAMMERID);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOTrainescape_WaitForDoor, true);
}

/**
 * Phase: 5 - Wait for door
 * Summary: Wait for the base door to finish opening, about 2 minutes after the button press.
 * Entity: path_track
 * Bot action: none
 * Confirmation: The door reaches its last path_track.
 */
static void ZPOTrainescape_WaitForDoor(const char[] output, int caller, int activator, float delay)
{
	ZPOTrainescape_ChatMsgSurvivors("Wait for the base door to open!");

	int track = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "win_door_path_2");

	if (track == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_trainescape_v5b_fix: Failed to find the win_door_path_2 path_track!");
		return;
	}

	// ResetObjective alone does not change the bot behavior, set NONE first.
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
	HookSingleEntityOutput(track, "OnPass", ZPOTrainescape_RunToBase, true);
}

/**
 * Phase: 6 - Run to base
 * Summary: Get into the refugee base through the open door.
 * Entity: trigger_once
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The base trigger is touched and the game ends.
 */
static void ZPOTrainescape_RunToBase(const char[] output, int caller, int activator, float delay)
{
	ZPOTrainescape_ChatMsgSurvivors("The door is open, ESCAPE!");

	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", BASE_TRIGGER_HAMMERID);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_trainescape_v5b_fix: Failed to find the base trigger_once! Hammer ID: %i", BASE_TRIGGER_HAMMERID);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}
