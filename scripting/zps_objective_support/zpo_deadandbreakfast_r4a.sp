/**
 * zpo_deadandbreakfast_r4a.sp
 *
 * NavBot ZPS objective support module for the zpo_deadandbreakfast_r4a map.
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

static bool s_bDocumentTimerHooked;
static bool s_bBedroomKeyDone;
static bool s_bLabDone;

static const int s_LabEquipmentIDs[6] = { 539717, 539733, 539785, 539915, 539936, 540053 };

void ZPODeadAndBreakfastR4a_Init()
{
	g_ThinkFunc = ZPODeadAndBreakfastR4a_Think;
	s_bDocumentTimerHooked = false;
	s_bBedroomKeyDone = false;
	s_bLabDone = false;

	ZPODeadAndBreakfastR4a_OfficeKey();
}

void ZPODeadAndBreakfastR4a_Think()
{
}

static void ZPODeadAndBreakfastR4a_ChatMsgSurvivors(const char[] msg)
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
 * Phase: 0 - Office key
 * Summary: Find the office key.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The key button is pressed.
 */
static void ZPODeadAndBreakfastR4a_OfficeKey()
{
	const int hammerid = 1519;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

	if (button == INVALID_ENT_REFERENCE)
	{
		ZPODeadAndBreakfastR4a_Document("", -1, -1, 0.0);
		return;
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Find the office key!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPODeadAndBreakfastR4a_Document, true);
}

/**
 * Phase: 1 - Document
 * Summary: Study the document.
 * Entity: func_button, logic_timer
 * Bot action: USE_BUTTON
 * Confirmation: The study timer fires.
 */
static void ZPODeadAndBreakfastR4a_Document(const char[] output, int caller, int activator, float delay)
{
	const int timerid = 935482;
	int timer = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "logic_timer", timerid);

	if (timer == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the document logic_timer! Hammer ID: %i", timerid);
		return;
	}

	if (!s_bDocumentTimerHooked)
	{
		s_bDocumentTimerHooked = true;
		HookSingleEntityOutput(timer, "OnTimer", ZPODeadAndBreakfastR4a_Bookcase, true);
	}

	const int buttonid = 717037;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the document func_button! Hammer ID: %i", buttonid);
		return;
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Study the document on the desk!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPODeadAndBreakfastR4a_DocumentHold, true);
}

/**
 * Phase: 1.1 - Document hold
 * Summary: Stay at the desk.
 * Entity: func_button, trigger_multiple
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The study timer fires; leaving the desk restarts Phase 1.
 */
static void ZPODeadAndBreakfastR4a_DocumentHold(const char[] output, int caller, int activator, float delay)
{
	const int triggerid = 935136;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_multiple", triggerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the document trigger_multiple! Hammer ID: %i", triggerid);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(caller);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(trigger, "OnEndTouchAll", ZPODeadAndBreakfastR4a_Document, true);
}

/**
 * Phase: 2 - Bookcase
 * Summary: Press the bookcase switch.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The bookcase is fully open.
 */
static void ZPODeadAndBreakfastR4a_Bookcase(const char[] output, int caller, int activator, float delay)
{
	const int doorid = 605502;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", doorid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the bookcase func_door! Hammer ID: %i", doorid);
		return;
	}

	const int keyid = 1532;

	if (FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", keyid) == INVALID_ENT_REFERENCE)
	{
		ZPODeadAndBreakfastR4a_SecretPicture("", -1, -1, 0.0);
		return;
	}

	if (GetEntProp(door, Prop_Data, "m_toggle_state") == 0)
	{
		ZPODeadAndBreakfastR4a_BedroomKey("", door, -1, 0.0);
		return;
	}

	const int buttonid = 2012;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the bookcase func_button! Hammer ID: %i", buttonid);
		return;
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Press the bookcase switch!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(door, "OnFullyOpen", ZPODeadAndBreakfastR4a_BedroomKey, true);
}

/**
 * Phase: 3 - BedroomKey
 * Summary: Find the master bedroom key.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The key button is pressed; the bookcase closing first returns to Phase 2.
 */
static void ZPODeadAndBreakfastR4a_BedroomKey(const char[] output, int caller, int activator, float delay)
{
	if (s_bBedroomKeyDone)
	{
		return;
	}

	const int buttonid = 1532;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		ZPODeadAndBreakfastR4a_SecretPicture("", -1, -1, 0.0);
		return;
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Get the master bedroom key!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPODeadAndBreakfastR4a_SecretPicture, true);
	HookSingleEntityOutput(caller, "OnClose", ZPODeadAndBreakfastR4a_BookcaseClosed, true);
}

/**
 * Phase: 3.1 - Bookcase closed
 * Summary: Reopen the bookcase.
 * Entity: func_button
 * Bot action: USE_BUTTON (Phase 2)
 * Confirmation: Returns to Phase 2 while the key is still there.
 */
static void ZPODeadAndBreakfastR4a_BookcaseClosed(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 1532;

	if (FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid) == INVALID_ENT_REFERENCE)
	{
		return;
	}

	ZPODeadAndBreakfastR4a_Bookcase("", caller, -1, 0.0);
}

/**
 * Phase: 4 - SecretPicture
 * Summary: Break the out of place picture.
 * Entity: func_breakable
 * Bot action: DESTROY_ENTITY
 * Confirmation: The picture breaks.
 */
static void ZPODeadAndBreakfastR4a_SecretPicture(const char[] output, int caller, int activator, float delay)
{
	s_bBedroomKeyDone = true;

	const int pictureid = 105357;
	int picture = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", pictureid);

	if (picture == INVALID_ENT_REFERENCE)
	{
		ZPODeadAndBreakfastR4a_SecretSwitch("", -1, -1, 0.0);
		return;
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Break the picture that is out of place!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(picture);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
	HookSingleEntityOutput(picture, "OnBreak", ZPODeadAndBreakfastR4a_SecretSwitch, true);
}

/**
 * Phase: 5 - SecretSwitch
 * Summary: Press the secret switch.
 * Entity: func_rot_button, func_door_rotating
 * Bot action: USE_BUTTON
 * Confirmation: The switch is pressed.
 */
static void ZPODeadAndBreakfastR4a_SecretSwitch(const char[] output, int caller, int activator, float delay)
{
	const int doorid = 105196;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door_rotating", doorid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the secret func_door_rotating! Hammer ID: %i", doorid);
		return;
	}

	if (GetEntProp(door, Prop_Data, "m_toggle_state") != 1)
	{
		ZPODeadAndBreakfastR4a_Generator("", door, -1, 0.0);
		return;
	}

	const int buttonid = 108414;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_rot_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the secret func_rot_button! Hammer ID: %i", buttonid);
		return;
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Press the secret switch!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPODeadAndBreakfastR4a_Generator, true);
}

/**
 * Phase: 6 - Generator
 * Summary: Pull the generator lever.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The lever is pulled.
 */
static void ZPODeadAndBreakfastR4a_Generator(const char[] output, int caller, int activator, float delay)
{
	const int leverid = 1429795;
	int lever = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", leverid);

	if (lever == INVALID_ENT_REFERENCE)
	{
		ZPODeadAndBreakfastR4a_Shutter("", -1, -1, 0.0);
		return;
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Start the generator!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(lever);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(lever, "OnPressed", ZPODeadAndBreakfastR4a_Shutter, true);
}

/**
 * Phase: 7 - Shutter
 * Summary: Wait at the shutter.
 * Entity: path_track
 * Bot action: MOVETO
 * Confirmation: The shutter reaches the top.
 */
static void ZPODeadAndBreakfastR4a_Shutter(const char[] output, int caller, int activator, float delay)
{
	if (caller == -1)
	{
		const int shutterid = 1240;
		int shutter = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_tracktrain", shutterid);

		if (shutter == INVALID_ENT_REFERENCE)
		{
			LogError("zpo_deadandbreakfast_r4a: Failed to find the shutter func_tracktrain! Hammer ID: %i", shutterid);
			return;
		}

		float origin[3];
		GetEntPropVector(shutter, Prop_Data, "m_vecOrigin", origin);

		if (origin[2] >= -1051.0)
		{
			ZPODeadAndBreakfastR4a_Sprinkler("", -1, -1, 0.0);
			return;
		}
	}

	const int trackid = 1253;
	int track = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "path_track", trackid);

	if (track == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the shutter path_track! Hammer ID: %i", trackid);
		return;
	}

	float goal[3] = { 796.0, -1075.4, -1167.0 };

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Generator is powering up! Wait for the shutter!");
	NavBotZPSModInterface.ResetObjective();
	CanAllBotsReachGoal(goal);
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(track, "OnPass", ZPODeadAndBreakfastR4a_Sprinkler, true);
}

/**
 * Phase: 8 - Sprinkler
 * Summary: Turn on the fire sprinkler.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The valve button is pressed.
 */
static void ZPODeadAndBreakfastR4a_Sprinkler(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 32811;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		ZPODeadAndBreakfastR4a_Cardkey("", -1, -1, 0.0);
		return;
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Turn on the fire sprinkler!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPODeadAndBreakfastR4a_Cardkey, true);
}

/**
 * Phase: 9 - Cardkey
 * Summary: Get the laboratory cardkey.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The cardkey button is pressed.
 */
static void ZPODeadAndBreakfastR4a_Cardkey(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 2007;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the cardkey func_button! Hammer ID: %i", buttonid);
		return;
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Find the cardkey to the laboratory!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPODeadAndBreakfastR4a_LabDoor, true);
}

/**
 * Phase: 10 - LabDoor
 * Summary: Open the laboratory door.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The lab door button is pressed.
 */
static void ZPODeadAndBreakfastR4a_LabDoor(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "labtogglebuttonfirst");

	if (button == INVALID_ENT_REFERENCE)
	{
		ZPODeadAndBreakfastR4a_Lab("", -1, -1, 0.0);
		return;
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Open the laboratory door!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPODeadAndBreakfastR4a_Lab, true);
}

/**
 * Phase: 11 - Lab
 * Summary: Shut down the virus control and destroy the lab equipment.
 * Entity: func_button, func_breakable, info_beacon, math_counter
 * Bot action: USE_BUTTON, DESTROY_ENTITY
 * Confirmation: The objective counter hits its maximum.
 */
static void ZPODeadAndBreakfastR4a_Lab(const char[] output, int caller, int activator, float delay)
{
	const int counterid = 657412;
	int counter = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "math_counter", counterid);

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the lab math_counter! Hammer ID: %i", counterid);
		return;
	}

	HookSingleEntityOutput(counter, "OnHitMax", ZPODeadAndBreakfastR4a_BoothCode, true);

	const int buttonid = 1631;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the virus control func_button! Hammer ID: %i", buttonid);
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPODeadAndBreakfastR4a_LabNext, true);

	for (int i = 0; i < sizeof(s_LabEquipmentIDs); i++)
	{
		int equipment = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", s_LabEquipmentIDs[i]);

		if (equipment != INVALID_ENT_REFERENCE)
		{
			HookSingleEntityOutput(equipment, "OnBreak", ZPODeadAndBreakfastR4a_LabNext, true);
		}
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Shut down the virus control and destroy the lab equipment!");
	ZPODeadAndBreakfastR4a_LabNext("", -1, -1, 0.0);
}

/**
 * Phase: 11.1 - Lab next target
 * Summary: Pick the next lab target.
 * Entity: func_button, func_breakable, info_beacon
 * Bot action: USE_BUTTON, DESTROY_ENTITY
 * Confirmation: Runs again after each press or break.
 */
static void ZPODeadAndBreakfastR4a_LabNext(const char[] output, int caller, int activator, float delay)
{
	if (s_bLabDone)
	{
		return;
	}

	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", 1631);
	bool virusOn = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "info_beacon", "virus_beacon") != INVALID_ENT_REFERENCE;

	if (virusOn && button != INVALID_ENT_REFERENCE && button != caller)
	{
		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveUseButton(button);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
		return;
	}

	for (int i = 0; i < sizeof(s_LabEquipmentIDs); i++)
	{
		int equipment = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", s_LabEquipmentIDs[i]);

		if (equipment != INVALID_ENT_REFERENCE && equipment != caller)
		{
			NavBotZPSModInterface.ResetObjective();
			NavBotZPSModInterface.SetObjectiveGenericTargetEntity(equipment);
			NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
			return;
		}
	}
}

/**
 * Phase: 12 - BoothCode
 * Summary: Get the security booth code.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The booth code button is pressed.
 */
static void ZPODeadAndBreakfastR4a_BoothCode(const char[] output, int caller, int activator, float delay)
{
	s_bLabDone = true;

	const int buttonid = 143441;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_deadandbreakfast_r4a: Failed to find the booth code func_button! Hammer ID: %i", buttonid);
		return;
	}

	ZPODeadAndBreakfastR4a_ChatMsgSurvivors("Lab shut down! Get the security booth code from the armory!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}
