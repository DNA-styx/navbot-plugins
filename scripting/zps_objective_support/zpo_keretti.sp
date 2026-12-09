/**
 * zpo_keretti.sp
 *
 * NavBot ZPS objective support module for the zpo_keretti map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.14.0
 * Author: Claude.ai guided by DNA.styx
 *
 * Status: {good / usable / partially complete / unusable}
 *
 * Issues: {description of things that do not work, or "none known"}
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

static bool s_MineDoorDone;
static int s_ParallelOrder[2] = { 0, 1 }; // 0 = Radio, 1 = Files
static int s_ParallelIndex;
static bool s_FilesPhaseActive;
static int s_FileHammerIDs[4] = { 269523, 269836, 269880, 269862 };
static int s_CurrentFileRef = INVALID_ENT_REFERENCE;

static const int WAREHOUSE_BUTTON_HAMMERID = 101494;
static const int HIDDEN_BUTTON_HAMMERID = 372483;

// Side-task step values
#define SIDETASK_NONE 0
#define SIDETASK_AT_BUTTON 1
#define SIDETASK_AT_DOOR 2

static bool s_SideTaskActive;
static int s_SideTaskStep = SIDETASK_NONE;
static int s_SideTaskUserId;
static int s_iRoundSerial;

void ZPOKeretti_Init()
{
	g_ThinkFunc = ZPOKeretti_Think;
	s_MineDoorDone = false;
	s_ParallelIndex = 0;
	s_FilesPhaseActive = false;
	s_CurrentFileRef = INVALID_ENT_REFERENCE;
	s_SideTaskActive = false;
	s_SideTaskStep = SIDETASK_NONE;
	s_SideTaskUserId = 0;
	s_iRoundSerial++;

	// Delayed chat announcement and side task start.
	CreateTimer(3.0, ZPOKeretti_Timer_AnnounceMineDoor, s_iRoundSerial, TIMER_FLAG_NO_MAPCHANGE);

	ZPOKeretti_StartMineDoor();
}

void ZPOKeretti_Think()
{
	if (s_FilesPhaseActive)
	{
		ZPOKeretti_UpdateFileObjective();
	}

	if (s_SideTaskActive)
	{
		ZPOKeretti_UpdateSideTask();
	}
}

// Helpers used by more than one phase.

static void ZPOKeretti_ChatMsgSurvivors(const char[] msg)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}
}

static void ZPOKeretti_ShuffleIntArray(int[] arr, int size)
{
	for (int i = 0; i < size - 1; i++)
	{
		int j = GetRandomInt(i, size - 1);
		int temp = arr[i];
		arr[i] = arr[j];
		arr[j] = temp;
	}
}

static void ZPOKeretti_StartParallelPhase(int which)
{
	if (which == 0)
	{
		ZPOKeretti_StartWarehouseDoorPhase();
	}
	else
	{
		ZPOKeretti_StartFilesPhase();
	}
}

static void ZPOKeretti_AdvanceParallelPhase()
{
	s_ParallelIndex++;

	if (s_ParallelIndex >= sizeof(s_ParallelOrder))
	{
		ZPOKeretti_WaitForGate();
		return;
	}

	ZPOKeretti_StartParallelPhase(s_ParallelOrder[s_ParallelIndex]);
}

/**
 * Phase: 0 - MineDoor
 * Summary: Open the mine door.
 * Entity: func_button / func_button / func_door
 * Bot action: USE_BUTTON, then USE_BUTTON
 * Confirmation: door's OnFullyOpen output
 */
static void ZPOKeretti_StartMineDoor()
{
	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "mine_door");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find mine_door func_door!");
		return;
	}

	int survivorRelay = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_relay", "door_trigger_survivors");

	if (survivorRelay == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find door_trigger_survivors logic_relay!");
		return;
	}

	int zombieRelay = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_relay", "door_trigger_zombies");

	if (zombieRelay == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find door_trigger_zombies logic_relay!");
		return;
	}

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "mine_door_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find mine_door_button func_button!");
		return;
	}

	HookSingleEntityOutput(door, "OnFullyOpen", ZPOKeretti_OnMineDoorOpened, true);

	// Both relays can fire many times: survivors open the door, zombies close it again.
	HookSingleEntityOutput(survivorRelay, "OnTrigger", ZPOKeretti_OnMineDoorOpening, false);
	HookSingleEntityOutput(zombieRelay, "OnTrigger", ZPOKeretti_ReassignMineDoorButton, false);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOKeretti_ReassignMineDoorButton, true);
}

static void ZPOKeretti_ReassignMineDoorButton(const char[] output, int caller, int activator, float delay)
{
	if (s_MineDoorDone)
	{
		return;
	}

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "button_mine_door");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find button_mine_door func_button!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

static void ZPOKeretti_OnMineDoorOpening(const char[] output, int caller, int activator, float delay)
{
	if (s_MineDoorDone)
	{
		return;
	}

	float goal[3] = { 2052.2, -205.1, 328.0 };

	NavBotZPSModInterface.ResetObjective();
	CanAllBotsReachGoal(goal);
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
}

static void ZPOKeretti_OnMineDoorOpened(const char[] output, int caller, int activator, float delay)
{
	s_MineDoorDone = true;

	NavBotZPSModInterface.ResetObjective();

	ZPOKeretti_ShuffleIntArray(s_ParallelOrder, sizeof(s_ParallelOrder));
	s_ParallelIndex = 0;
	ZPOKeretti_StartParallelPhase(s_ParallelOrder[0]);
}

/**
 * Phase: 1 - WarehouseDoor
 * Summary: Open the warehouse door.
 * Entity: func_button / func_tracktrain / path_track
 * Bot action: USE_BUTTON
 * Confirmation: last path_track's OnPass output
 */
static void ZPOKeretti_StartWarehouseDoorPhase()
{
	int radioButton = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "obj2_button");

	if (radioButton == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find obj2_button func_button!");
		return;
	}

	// The map locks the radio button once the radio is captured.
	if (GetEntProp(radioButton, Prop_Data, "m_bLocked") != 0)
	{
		ZPOKeretti_AdvanceParallelPhase();
		return;
	}

	ZPOKeretti_ChatMsgSurvivors("Everyone get to the radio!");

	int train = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_tracktrain", "tracktrain_wearhouse_door");

	if (train == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find tracktrain_wearhouse_door func_tracktrain!");
		return;
	}

	int trackStart = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "tracktrain_wearhouse_track1");

	if (trackStart == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find tracktrain_wearhouse_track1 path_track!");
		return;
	}

	int trackEnd = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "tracktrain_wearhouse_track2");

	if (trackEnd == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find tracktrain_wearhouse_track2 path_track!");
		return;
	}

	float trainPos[3];
	float startPos[3];
	float endPos[3];
	GetEntPropVector(train, Prop_Data, "m_vecAbsOrigin", trainPos);
	GetEntPropVector(trackStart, Prop_Data, "m_vecAbsOrigin", startPos);
	GetEntPropVector(trackEnd, Prop_Data, "m_vecAbsOrigin", endPos);

	// The door rises from the first path_track to the last one.
	if (trainPos[2] >= endPos[2] - 4.0)
	{
		ZPOKeretti_ActivateRadioButton("", INVALID_ENT_REFERENCE, INVALID_ENT_REFERENCE, 0.0);
		return;
	}

	HookSingleEntityOutput(trackEnd, "OnPass", ZPOKeretti_ActivateRadioButton, true);

	// Door already moving: roam until it stops.
	if (trainPos[2] > startPos[2] + 4.0)
	{
		NavBotZPSModInterface.ResetObjective();
		return;
	}

	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", WAREHOUSE_BUTTON_HAMMERID);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find WarehouseDoor func_button! Hammer ID: %i", WAREHOUSE_BUTTON_HAMMERID);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOKeretti_OnWarehouseDoorButtonPressed, true);
}

static void ZPOKeretti_OnWarehouseDoorButtonPressed(const char[] output, int caller, int activator, float delay)
{
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 2 - Radio
 * Summary: Call for help on the radio.
 * Entity: func_button / trigger_capturepoint_zp
 * Bot action: USE_BUTTON, then MOVETO
 * Confirmation: capture point's completion output
 */
static void ZPOKeretti_ActivateRadioButton(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "obj2_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find obj2_button func_button!");
		return;
	}

	// The map locks the radio button once the radio is captured.
	if (GetEntProp(button, Prop_Data, "m_bLocked") != 0)
	{
		ZPOKeretti_AdvanceParallelPhase();
		return;
	}

	int capturepoint = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_capturepoint_zp", "RadioCapturePoint");

	if (capturepoint == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find RadioCapturePoint!");
		return;
	}

	HookSingleEntityOutput(capturepoint, "OnHumanCaptureCompleted", ZPOKeretti_OnRadioCaptureCompleted, true);

	// The radio button's press enables the capture point.
	if (GetEntProp(capturepoint, Prop_Data, "m_bDisabled") == 0)
	{
		ZPOKeretti_OnRadioButtonPressed("", INVALID_ENT_REFERENCE, INVALID_ENT_REFERENCE, 0.0);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOKeretti_OnRadioButtonPressed, true);
}

static void ZPOKeretti_OnRadioButtonPressed(const char[] output, int caller, int activator, float delay)
{
	float goal[3] = { -2160.0, 937.0, 320.0 };

	NavBotZPSModInterface.ResetObjective();
	CanAllBotsReachGoal(goal);
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
}

static void ZPOKeretti_OnRadioCaptureCompleted(const char[] output, int caller, int activator, float delay)
{
	NavBotZPSModInterface.ResetObjective();
	ZPOKeretti_AdvanceParallelPhase();
}

/**
 * Phase: 3 - Files
 * Summary: Destroy the company files.
 * Entity: func_breakable (x4) / math_counter
 * Bot action: DESTROY_ENTITY, repeated
 * Confirmation: counter's OnHitMax output
 */
static void ZPOKeretti_StartFilesPhase()
{
	bool anyLeft = false;

	for (int i = 0; i < sizeof(s_FileHammerIDs); i++)
	{
		if (FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", s_FileHammerIDs[i]) != INVALID_ENT_REFERENCE)
		{
			anyLeft = true;
			break;
		}
	}

	if (!anyLeft)
	{
		ZPOKeretti_AdvanceParallelPhase();
		return;
	}

	int counter = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "destroy_stuff_counter");

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find destroy_stuff_counter math_counter!");
		return;
	}

	HookSingleEntityOutput(counter, "OnHitMax", ZPOKeretti_OnFilesDestroyed, true);

	ZPOKeretti_ChatMsgSurvivors("Quick! Destroy the files now!");
	s_FilesPhaseActive = true;
	s_CurrentFileRef = INVALID_ENT_REFERENCE;
	ZPOKeretti_ShuffleIntArray(s_FileHammerIDs, sizeof(s_FileHammerIDs));
	ZPOKeretti_UpdateFileObjective();
}

static void ZPOKeretti_UpdateFileObjective()
{
	if (s_CurrentFileRef != INVALID_ENT_REFERENCE && EntRefToEntIndex(s_CurrentFileRef) != INVALID_ENT_REFERENCE)
	{
		return;
	}

	for (int i = 0; i < sizeof(s_FileHammerIDs); i++)
	{
		int entity = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", s_FileHammerIDs[i]);

		if (entity != INVALID_ENT_REFERENCE)
		{
			s_CurrentFileRef = EntIndexToEntRef(entity);
			NavBotZPSModInterface.SetObjectiveGenericTargetEntity(entity);
			NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
			return;
		}
	}

	NavBotZPSModInterface.ResetObjective();
}

static void ZPOKeretti_OnFilesDestroyed(const char[] output, int caller, int activator, float delay)
{
	s_FilesPhaseActive = false;
	NavBotZPSModInterface.ResetObjective();
	ZPOKeretti_AdvanceParallelPhase();
}

static void ZPOKeretti_WaitForGate()
{
	int gate = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "last_gate_brush");

	if (gate == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find last_gate_brush func_door!");
		return;
	}

	// m_toggle_state 0 is TS_AT_TOP: the gate has finished opening.
	if (GetEntProp(gate, Prop_Data, "m_toggle_state") == 0)
	{
		ZPOKeretti_StartFinale("", gate, INVALID_ENT_REFERENCE, 0.0);
		return;
	}

	HookSingleEntityOutput(gate, "OnFullyOpen", ZPOKeretti_StartFinale, true);
}

/**
 * Phase: 4 - Finale
 * Summary: Turn the wheel and hit the button.
 * Entity: func_door_rotating / func_button
 * Bot action: USE_BUTTON, then USE_BUTTON
 * Confirmation: wheel's OnFullyOpen output
 */
static void ZPOKeretti_StartFinale(const char[] output, int caller, int activator, float delay)
{
	ZPOKeretti_ChatMsgSurvivors("This is it, turn the wheel and hit the button!");

	int wheel = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door_rotating", "zombiecage_1_trap_1_flamejet_wheel_1");

	if (wheel == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find zombiecage_1_trap_1_flamejet_wheel_1 func_door_rotating!");
		return;
	}

	// m_toggle_state 0 is TS_AT_TOP: the wheel has already been turned.
	if (GetEntProp(wheel, Prop_Data, "m_toggle_state") == 0)
	{
		ZPOKeretti_OnFinaleWheelOpened("", wheel, INVALID_ENT_REFERENCE, 0.0);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(wheel);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(wheel, "OnFullyOpen", ZPOKeretti_OnFinaleWheelOpened, true);
}

static void ZPOKeretti_OnFinaleWheelOpened(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "button_fire_me");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find button_fire_me func_button!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Side task (not a scored objective, runs alongside the phases above)
 * Summary: Grab the hidden weapons and ammo.
 * Entity: func_button / func_door_rotating
 * Bot action: NAVBOT_PLUGINCMD_USE_ENTITY, then again
 * Confirmation: polled command-running state
 */
static void ZPOKeretti_Timer_AnnounceMineDoor(Handle timer, int roundSerial)
{
	// Ignore a timer left over from a previous round.
	if (roundSerial != s_iRoundSerial)
	{
		return;
	}

	ZPOKeretti_ChatMsgSurvivors("Let's close the mine door first");
	ZPOKeretti_StartSideTask();
}

static void ZPOKeretti_StartSideTask()
{
	int candidates[MAXPLAYERS + 1];
	int count = 0;

	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && IsPlayerAlive(client) && GetClientTeam(client) == 2 && NavBotManager.IsNavBot(client))
		{
			candidates[count] = client;
			count++;
		}
	}

	if (count == 0)
	{
		return;
	}

	int chosen = candidates[GetRandomInt(0, count - 1)];

	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", HIDDEN_BUTTON_HAMMERID);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_keretti: Failed to find hidden_door unlock func_button! Hammer ID: %i", HIDDEN_BUTTON_HAMMERID);
		return;
	}

	NavBot bot = NavBotManager.GetNavBotByIndex(chosen);

	if (bot == NULL_NAVBOT)
	{
		return;
	}

	bot.SendPluginCommand(NAVBOT_PLUGINCMD_USE_ENTITY, button);

	s_SideTaskUserId = GetClientUserId(chosen);
	s_SideTaskStep = SIDETASK_AT_BUTTON;
	s_SideTaskActive = true;
}

static void ZPOKeretti_UpdateSideTask()
{
	int client = GetClientOfUserId(s_SideTaskUserId);

	if (client == 0 || !IsClientInGame(client) || !IsPlayerAlive(client))
	{
		s_SideTaskActive = false;
		return;
	}

	NavBot bot = NavBotManager.GetNavBotByIndex(client);

	if (bot == NULL_NAVBOT)
	{
		s_SideTaskActive = false;
		return;
	}

	// The game can move the bot to the zombie team after it was picked.
	if (GetClientTeam(client) != 2)
	{
		bot.SendPluginCommand(NAVBOT_PLUGINCMD_STOPCMD);
		s_SideTaskActive = false;
		return;
	}

	if (NavBotBehaviorInterface.IsRunningPluginCommand(bot.GetBehaviorInterface()))
	{
		return;
	}

	if (s_SideTaskStep == SIDETASK_AT_BUTTON)
	{
		int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door_rotating", "hidden_door");

		if (door == INVALID_ENT_REFERENCE)
		{
			LogError("zpo_keretti: Failed to find hidden_door func_door_rotating!");
			s_SideTaskActive = false;
			return;
		}

		bot.SendPluginCommand(NAVBOT_PLUGINCMD_USE_ENTITY, door);
		s_SideTaskStep = SIDETASK_AT_DOOR;
		return;
	}

	s_SideTaskActive = false;
}
