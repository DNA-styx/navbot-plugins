/**
 * zpo_quarentena_dc_v3.sp
 *
 * NavBot ZPS objective support module for the zpo_quarentena_dc_v3 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.16.0
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

enum ZPOQuarentenaDcV3Phase
{
	QUARENTENA_PHASE_NONE = 0,
	QUARENTENA_PHASE_STOOL,
	QUARENTENA_PHASE_NIGHTVISION,
	QUARENTENA_PHASE_KEYS
};

static ZPOQuarentenaDcV3Phase s_CurrentPhase = QUARENTENA_PHASE_NONE;
static int s_WaitingButton = INVALID_ENT_REFERENCE;
static float s_WaitingButtonStart[3];
static bool s_HoldStarted = false;
static float s_NextStoolLookup = 0.0;

void ZPOQuarentenaDcV3_Init()
{
	g_ThinkFunc = ZPOQuarentenaDcV3_Think;
	s_CurrentPhase = QUARENTENA_PHASE_NONE;
	s_WaitingButton = INVALID_ENT_REFERENCE;
	s_HoldStarted = false;

	ZPOQuarentenaDcV3_Enter();
}

// The stool, nightvision and keys buttons are parked until the map script
// teleports them into place; send bots once the button has moved.
void ZPOQuarentenaDcV3_Think()
{
	if (s_CurrentPhase == QUARENTENA_PHASE_NONE)
	{
		return;
	}

	int button = EntRefToEntIndex(s_WaitingButton);

	if (button == INVALID_ENT_REFERENCE && s_CurrentPhase == QUARENTENA_PHASE_STOOL)
	{
		// The stool button can be created by the map script after the blood
		// sample is taken; once it exists it is already in place.
		if (GetGameTime() < s_NextStoolLookup)
		{
			return;
		}

		s_NextStoolLookup = GetGameTime() + 1.0;
		button = ZPOQuarentenaDcV3_FindButtonByName("bloodsample_button");

		if (button == INVALID_ENT_REFERENCE)
		{
			return;
		}

		GetEntPropVector(button, Prop_Data, "m_vecAbsOrigin", s_WaitingButtonStart);
		s_WaitingButtonStart[2] += 1000.0;
	}

	if (button == INVALID_ENT_REFERENCE)
	{
		s_CurrentPhase = QUARENTENA_PHASE_NONE;
		return;
	}

	if (s_CurrentPhase == QUARENTENA_PHASE_STOOL)
	{
		float origin[3];
		GetEntPropVector(button, Prop_Data, "m_vecAbsOrigin", origin);

		if (GetVectorDistance(origin, s_WaitingButtonStart) < 32.0)
		{
			return;
		}
	}
	else if (ZPOQuarentenaDcV3_IsInHoldingRoom(button))
	{
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);

	if (s_CurrentPhase == QUARENTENA_PHASE_STOOL)
	{
		HookSingleEntityOutput(button, "OnPressed", ZPOQuarentenaDcV3_Noise, true);
	}
	else if (s_CurrentPhase == QUARENTENA_PHASE_NIGHTVISION)
	{
		HookSingleEntityOutput(button, "OnPressed", ZPOQuarentenaDcV3_Stalker, true);
	}
	else
	{
		HookSingleEntityOutput(button, "OnPressed", ZPOQuarentenaDcV3_CallElevator, true);
	}

	s_CurrentPhase = QUARENTENA_PHASE_NONE;
}

static void ZPOQuarentenaDcV3_ChatMsgSurvivors(const char[] msg)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}
}

static int ZPOQuarentenaDcV3_FindButtonByName(const char[] name)
{
	char targetname[64];
	int entity = INVALID_ENT_REFERENCE;

	while ((entity = FindEntityByClassname(entity, "func_button")) != INVALID_ENT_REFERENCE)
	{
		GetEntPropString(entity, Prop_Data, "m_iName", targetname, sizeof(targetname));

		if (StrEqual(targetname, name))
		{
			return entity;
		}
	}

	return INVALID_ENT_REFERENCE;
}

static bool ZPOQuarentenaDcV3_IsInHoldingRoom(int entity)
{
	float origin[3];
	GetEntPropVector(entity, Prop_Data, "m_vecAbsOrigin", origin);

	return origin[0] > -700.0 && origin[0] < -150.0
		&& origin[1] > -500.0 && origin[1] < 100.0
		&& origin[2] > -420.0 && origin[2] < -250.0;
}

/**
 * Phase: 0 - Enter
 * Summary: Wait for the building door to open.
 * Entity: func_door_rotating
 * Bot action: none
 * Confirmation: The building door opens.
 */
static void ZPOQuarentenaDcV3_Enter()
{
	const int hammerid = 1297782;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door_rotating", hammerid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the building door! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(door, "OnOpen", ZPOQuarentenaDcV3_Doorknob, true);
}

/**
 * Phase: 1 - Doorknob
 * Summary: Break the top floor apartment doorknob.
 * Entity: func_breakable
 * Bot action: DESTROY_ENTITY
 * Confirmation: The doorknob breaks.
 */
static void ZPOQuarentenaDcV3_Doorknob(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 5803971;
	int knob = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", hammerid);

	if (knob == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the doorknob! Hammer ID: %i", hammerid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Break the lock on the top floor apartment!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(knob);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
	HookSingleEntityOutput(knob, "OnBreak", ZPOQuarentenaDcV3_TapeRecorder, true);
}

/**
 * Phase: 2 - Tape recorder
 * Summary: Play the tape recorder.
 * Entity: func_button, filter_activator_team
 * Bot action: USE_BUTTON
 * Confirmation: A survivor's press passes the filter.
 */
static void ZPOQuarentenaDcV3_TapeRecorder(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 5677617;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the tape recorder button! Hammer ID: %i", buttonid);
		return;
	}

	const int filterid = 5791932;
	int filter = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "filter_activator_team", filterid);

	if (filter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the tape recorder filter! Hammer ID: %i", filterid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Play the tape recorder!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(filter, "OnPass", ZPOQuarentenaDcV3_Listen, true);
}

/**
 * Phase: 3 - Listen
 * Summary: Wait outside the apartment while the tape plays.
 * Entity: math_counter
 * Bot action: MOVETO
 * Confirmation: The evidence counter hits its maximum.
 */
static void ZPOQuarentenaDcV3_Listen(const char[] output, int caller, int activator, float delay)
{
	const int counterid = 1519045;
	int counter = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "math_counter", counterid);

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the evidence counter! Hammer ID: %i", counterid);
		return;
	}

	float goal[3] = { -12.9, 1092.0, 1088.0 };
	CanAllBotsReachGoal(goal);

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Listen to the tape!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(counter, "OnHitMax", ZPOQuarentenaDcV3_Music, true);
}

/**
 * Phase: 4 - Music
 * Summary: Turn off the music downstairs.
 * Entity: func_button, logic_timer
 * Bot action: USE_BUTTON
 * Confirmation: A survivor presses the button, or the music objective times out.
 */
static void ZPOQuarentenaDcV3_Music(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 1337824;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the music button! Hammer ID: %i", buttonid);
		return;
	}

	const int timerid = 1430669;
	int timer = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "logic_timer", timerid);

	if (timer == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the music fail timer! Hammer ID: %i", timerid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Turn off the music downstairs!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOQuarentenaDcV3_Hold, true);
	HookSingleEntityOutput(timer, "OnTimer", ZPOQuarentenaDcV3_Hold, true);
}

/**
 * Phase: 5 - Hold
 * Summary: Wait outside the apartment until the noises start above the ceiling.
 * Entity: logic_timer
 * Bot action: MOVETO
 * Confirmation: The footsteps timer fires.
 */
static void ZPOQuarentenaDcV3_Hold(const char[] output, int caller, int activator, float delay)
{
	if (s_HoldStarted)
	{
		return;
	}

	s_HoldStarted = true;

	const int timerid = 1343557;
	int timer = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "logic_timer", timerid);

	if (timer == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the footsteps timer! Hammer ID: %i", timerid);
		return;
	}

	float goal[3] = { -12.9, 1092.0, 1088.0 };
	CanAllBotsReachGoal(goal);

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Go back to the apartment!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(timer, "OnTimer", ZPOQuarentenaDcV3_Ceiling, true);
}

/**
 * Phase: 6 - Ceiling
 * Summary: Break the ceiling where the noises come from.
 * Entity: func_breakable
 * Bot action: DESTROY_ENTITY
 * Confirmation: The ceiling breaks.
 */
static void ZPOQuarentenaDcV3_Ceiling(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 1343146;
	int ceiling = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", hammerid);

	if (ceiling == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the ceiling! Hammer ID: %i", hammerid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Investigate the noises above the ceiling!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(ceiling);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
	HookSingleEntityOutput(ceiling, "OnBreak", ZPOQuarentenaDcV3_Ladder, true);
}

/**
 * Phase: 7 - Ladder
 * Summary: Put the ladder in position under the ceiling hole.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: A survivor presses the ladder button.
 */
static void ZPOQuarentenaDcV3_Ladder(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 1478707;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the ladder button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Put the ladder under the ceiling hole!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOQuarentenaDcV3_BloodSample, true);
}

/**
 * Phase: 8 - Blood sample
 * Summary: Take the blood sample in the ceiling.
 * Entity: func_button, filter_activator_team
 * Bot action: USE_BUTTON
 * Confirmation: A survivor's press passes the blood sample filter.
 */
static void ZPOQuarentenaDcV3_BloodSample(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 5677611;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the blood sample button! Hammer ID: %i", buttonid);
		return;
	}

	const int filterid = 5846129;
	int filter = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "filter_activator_team", filterid);

	if (filter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the blood sample filter! Hammer ID: %i", filterid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Climb into the ceiling and take the blood sample!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(filter, "OnPass", ZPOQuarentenaDcV3_ExamineBlood, true);
}

/**
 * Phase: 9 - Examine blood
 * Summary: Examine the blood sample on the stool.
 * Entity: func_button
 * Bot action: USE_BUTTON once the button is teleported into place
 * Confirmation: A survivor presses the examine button.
 */
static void ZPOQuarentenaDcV3_ExamineBlood(const char[] output, int caller, int activator, float delay)
{
	int button = ZPOQuarentenaDcV3_FindButtonByName("bloodsample_button");

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Examine the blood sample!");
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
	s_NextStoolLookup = 0.0;
	s_WaitingButton = INVALID_ENT_REFERENCE;

	if (button != INVALID_ENT_REFERENCE)
	{
		GetEntPropVector(button, Prop_Data, "m_vecAbsOrigin", s_WaitingButtonStart);
		s_WaitingButton = EntIndexToEntRef(button);
	}

	s_CurrentPhase = QUARENTENA_PHASE_STOOL;
}

/**
 * Phase: 10 - Noise
 * Summary: Find out what made the noise.
 * Entity: info_beacon, prop_door_rotating
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The noise room door opens.
 */
static void ZPOQuarentenaDcV3_Noise(const char[] output, int caller, int activator, float delay)
{
	const int beaconid = 1472985;
	int beacon = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "info_beacon", beaconid);

	if (beacon == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the noise beacon! Hammer ID: %i", beaconid);
		return;
	}

	const int doorid = 5791322;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_door_rotating", doorid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the noise room door! Hammer ID: %i", doorid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Find out what made that noise!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(beacon);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(door, "OnOpen", ZPOQuarentenaDcV3_Interrogate, true);
}

/**
 * Phase: 11 - Interrogate
 * Summary: Interrogate the survivors.
 * Entity: info_beacon, math_counter
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The interrogation counter hits its maximum.
 */
static void ZPOQuarentenaDcV3_Interrogate(const char[] output, int caller, int activator, float delay)
{
	const int beaconid = 1473003;
	int beacon = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "info_beacon", beaconid);

	if (beacon == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the interrogation beacon! Hammer ID: %i", beaconid);
		return;
	}

	const int counterid = 1519095;
	int counter = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "math_counter", counterid);

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the interrogation counter! Hammer ID: %i", counterid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Interrogate the survivors!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(beacon);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(counter, "OnHitMax", ZPOQuarentenaDcV3_Nightvision, true);
}

/**
 * Phase: 12 - Nightvision
 * Summary: Find the nightvision goggles.
 * Entity: func_button
 * Bot action: USE_BUTTON once the button leaves the holding room
 * Confirmation: A survivor presses the goggles button.
 */
static void ZPOQuarentenaDcV3_Nightvision(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 1392587;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the nightvision button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Find the nightvision goggles!");
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
	s_WaitingButton = EntIndexToEntRef(button);
	s_CurrentPhase = QUARENTENA_PHASE_NIGHTVISION;
}

/**
 * Phase: 13 - Stalker
 * Summary: Go to the stalker's room; the nav prerequisite there has bots kill it.
 * Entity: func_breakable
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The stalker is killed.
 */
static void ZPOQuarentenaDcV3_Stalker(const char[] output, int caller, int activator, float delay)
{
	const int stalkerid = 1392509;
	int stalker = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", stalkerid);

	if (stalker == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the stalker! Hammer ID: %i", stalkerid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Kill the stalker on the top floor!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(stalker);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(stalker, "OnBreak", ZPOQuarentenaDcV3_SecondSample, true);
}

/**
 * Phase: 14 - Second sample
 * Summary: Take the stalker's blood sample.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: A survivor presses the blood sample button.
 */
static void ZPOQuarentenaDcV3_SecondSample(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 1392839;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the second blood sample button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Take the stalker's blood sample!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOQuarentenaDcV3_Keys, true);
}

/**
 * Phase: 15 - Keys
 * Summary: Pick up the keys.
 * Entity: func_button
 * Bot action: USE_BUTTON once the button leaves the holding room
 * Confirmation: A survivor presses the keys button.
 */
static void ZPOQuarentenaDcV3_Keys(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 1431358;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the keys button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Find the keys!");
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
	s_WaitingButton = EntIndexToEntRef(button);
	s_CurrentPhase = QUARENTENA_PHASE_KEYS;
}

/**
 * Phase: 16 - Call elevator
 * Summary: Call the elevator up.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: A survivor presses the call button.
 */
static void ZPOQuarentenaDcV3_CallElevator(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 1431219;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the elevator call button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Call the elevator up!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOQuarentenaDcV3_BoardElevator, true);
}

/**
 * Phase: 17 - Board elevator
 * Summary: Get into the elevator.
 * Entity: info_beacon, trigger_once
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor touches the elevator trigger.
 */
static void ZPOQuarentenaDcV3_BoardElevator(const char[] output, int caller, int activator, float delay)
{
	const int beaconid = 1473158;
	int beacon = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "info_beacon", beaconid);

	if (beacon == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the escape beacon! Hammer ID: %i", beaconid);
		return;
	}

	const int triggerid = 5537318;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", triggerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the elevator trigger! Hammer ID: %i", triggerid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Get into the elevator!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(beacon);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(trigger, "OnStartTouch", ZPOQuarentenaDcV3_Escape, true);
}

/**
 * Phase: 18 - Escape
 * Summary: Send the elevator down.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The round ends.
 */
static void ZPOQuarentenaDcV3_Escape(const char[] output, int caller, int activator, float delay)
{
	const int buttonid = 1431875;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_quarentena_dc_v3: Failed to find the elevator button! Hammer ID: %i", buttonid);
		return;
	}

	ZPOQuarentenaDcV3_ChatMsgSurvivors("Send the elevator down!");
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}
