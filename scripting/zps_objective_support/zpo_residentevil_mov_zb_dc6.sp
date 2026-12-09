/**
 * zpo_residentevil_mov_zb_dc6.sp
 *
 * NavBot ZPS objective support module for the zpo_residentevil_mov_zb_dc6 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.9.8
 * Author: Claude.ai guided by DNA.styx
 *
 * Status: Phases 0-10 of the map. Natural rounds pass Phases 0-6.4. Phases 7-9.6 written;
 *         Phase 10 (escape) not written.
 *
 * Issues:
 *  Phase 3 (Dining Hall B): occasional wipes in the Hive station stairwell (areas 5593/5601/5579).
 *  Phase 5 (Lasers): 2-3 survivors die in the laser corridor most runs (setpos -4456 6370 -575, area 104/738).
 *  Phase 7 (Keycard): team wiped by zombies around the Red Queen corridor in both natural test runs
 *           (areas 104/5570/4123, setpos -4740 6360 -575). High-danger area, not a navmesh fault.
 *  Phase 9.1 (Utility tunnel): zombies kill survivors at the ladder exit (setpos -5600 5035 -760).
 *  Phase 9.3 (To the vent): survivors fall to their deaths in area 5759 (setpos -7250 4060 -1190), and
 *           bots get stuck in the vent-room doorway (setpos -6794 4030 -348, area 6418); cause unknown.
 *  Phases 9.4-9.6: not yet reached in testing.
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

static bool s_bTrainStarted;
static int s_ChamberBotUserId;
static int s_ChamberButtonRef = INVALID_ENT_REFERENCE;
static float s_flZombieWaitEnd;
static float s_flNextZombieWait;
static int s_LastWordsRef = INVALID_ENT_REFERENCE;

void ZPOResidentEvilDC6_Init()
{
	g_ThinkFunc = ZPOResidentEvilDC6_Think;
	s_bTrainStarted = false;
	s_ChamberBotUserId = 0;
	s_ChamberButtonRef = INVALID_ENT_REFERENCE;
	s_flZombieWaitEnd = 0.0;
	s_flNextZombieWait = 0.0;
	s_LastWordsRef = INVALID_ENT_REFERENCE;

	ZPOResidentEvilDC6_HackPanel();
}

void ZPOResidentEvilDC6_Think()
{
	ZPOResidentEvilDC6_HoldZombies();
	ZPOResidentEvilDC6_CheckChamberButton();
	ZPOResidentEvilDC6_CheckShutdownUnlocked();
}

// While the train is boarding, keeps every alive zombie bot waiting, including
// zombies that respawn during the hold.
static void ZPOResidentEvilDC6_HoldZombies()
{
	float now = GetGameTime();

	if (now >= s_flZombieWaitEnd || now < s_flNextZombieWait)
	{
		return;
	}

	s_flNextZombieWait = now + 1.0;
	float remaining = s_flZombieWaitEnd - now;

	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client) || !NavBotManager.IsNavBot(client))
		{
			continue;
		}

		if (GetClientTeam(client) != 3 || !IsPlayerAlive(client))
		{
			continue;
		}

		NavBot zombie = NavBotManager.GetNavBotByIndex(client);

		if (zombie != NULL_NAVBOT)
		{
			zombie.SendPluginCommand(NAVBOT_PLUGINCMD_WAIT, remaining);
		}
	}
}

static void ZPOResidentEvilDC6_ChatMsgSurvivors(const char[] msg)
{
	LogDebugMessage("ResidentEvilDC6: Phase message: %s", msg);
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}
}

static NavBot ZPOResidentEvilDC6_GetChamberBot(int client)
{
	if (client <= 0 || !IsClientInGame(client) || !NavBotManager.IsNavBot(client))
	{
		return NULL_NAVBOT;
	}

	if (GetClientTeam(client) != 2 || !IsPlayerAlive(client))
	{
		return NULL_NAVBOT;
	}

	return NavBotManager.GetNavBotByIndex(client);
}

// Sends the chamber bot to press the given button. The first alive survivor
// bot becomes the chamber bot on the first call; later calls use only that bot.
static void ZPOResidentEvilDC6_SendChamberPress(int button)
{
	NavBot bot = NULL_NAVBOT;

	if (s_ChamberBotUserId != 0)
	{
		bot = ZPOResidentEvilDC6_GetChamberBot(GetClientOfUserId(s_ChamberBotUserId));
	}
	else
	{
		for (int client = 1; client <= MaxClients && bot == NULL_NAVBOT; client++)
		{
			bot = ZPOResidentEvilDC6_GetChamberBot(client);

			if (bot != NULL_NAVBOT)
			{
				s_ChamberBotUserId = GetClientUserId(client);
			}
		}
	}

	if (bot != NULL_NAVBOT)
	{
		bot.SendPluginCommand(NAVBOT_PLUGINCMD_USE_ENTITY, button);
	}
}

// Clears the objective when a button the map deletes on press is used, so
// bots roam until the phase's own completion event fires.
static void ZPOResidentEvilDC6_ClearObjective(const char[] output, int caller, int activator, float delay)
{
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 0 - Hack panel
 * Summary: Hack the mansion access panel.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The mirror doors start to open.
 */
static void ZPOResidentEvilDC6_HackPanel()
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "mirror_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: mirror_button");
		return;
	}

	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "mirror_door_01a");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_door! Name: mirror_door_01a");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Hack the access panel!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOResidentEvilDC6_ClearObjective, true);
	HookSingleEntityOutput(door, "OnOpen", ZPOResidentEvilDC6_RestorePower, true);
}

/**
 * Phase: 1 - Restore power
 * Summary: Restore power to the train.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The power switch is pressed.
 */
static void ZPOResidentEvilDC6_RestorePower(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "button_01");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: button_01");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Doors are open, restore power to the train!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOResidentEvilDC6_BoardTrain, true);
}

/**
 * Phase: 2 - Board train
 * Summary: Get on the train while zombie bots wait.
 * Entity: func_tracktrain, func_button
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The boarding delay ends, or the train start button is pressed.
 */
static void ZPOResidentEvilDC6_BoardTrain(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "tb1");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: tb1");
		return;
	}

	int train = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_tracktrain", "train");

	if (train == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_tracktrain! Name: train");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Power is on, get on the train!");

	s_flZombieWaitEnd = GetGameTime() + 25.0;
	s_flNextZombieWait = 0.0;

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(train);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(button, "OnPressed", ZPOResidentEvilDC6_RideTrain, true);
	CreateTimer(15.0, ZPOResidentEvilDC6_StartTrain, EntIndexToEntRef(button), TIMER_FLAG_NO_MAPCHANGE);
}

/**
 * Phase: 2.1 - Start train
 * Summary: Start the train.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The train start button is pressed.
 */
static Action ZPOResidentEvilDC6_StartTrain(Handle timer, int ref)
{
	int button = EntRefToEntIndex(ref);

	if (s_bTrainStarted || button == INVALID_ENT_REFERENCE)
	{
		return Plugin_Stop;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Everyone aboard, start the train!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);

	return Plugin_Stop;
}

/**
 * Phase: 2.2 - Ride train
 * Summary: Stay on the train until it reaches the Hive.
 * Entity: func_tracktrain, path_track
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The train reaches the Hive station.
 */
static void ZPOResidentEvilDC6_RideTrain(const char[] output, int caller, int activator, float delay)
{
	int track = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "p2");

	if (track == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find path_track! Name: p2");
		return;
	}

	int train = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_tracktrain", "train");

	if (train == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_tracktrain! Name: train");
		return;
	}

	s_bTrainStarted = true;
	s_flZombieWaitEnd = GetGameTime() + 10.0;

	ZPOResidentEvilDC6_ChatMsgSurvivors("Stay on the train!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(train);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(track, "OnPass", ZPOResidentEvilDC6_PlantCharge, true);
}

/**
 * Phase: 2.3 - Plant charge
 * Summary: Plant the charge on the Hive entrance.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The charge button is pressed.
 */
static void ZPOResidentEvilDC6_PlantCharge(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "c4_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: c4_button");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Plant the charge on the Hive entrance!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOResidentEvilDC6_ClearBlast, true);
}

/**
 * Phase: 2.4 - Clear blast
 * Summary: Roam until the Hive entrance opens.
 * Entity: func_door
 * Bot action: None (ResetObjective)
 * Confirmation: The Hive entrance is fully open.
 */
static void ZPOResidentEvilDC6_ClearBlast(const char[] output, int caller, int activator, float delay)
{
	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "Hive_main_entrance");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_door! Name: Hive_main_entrance");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Charge planted, get clear!");

	NavBotZPSModInterface.ResetObjective();
	HookSingleEntityOutput(door, "OnFullyOpen", ZPOResidentEvilDC6_DiningHall, true);
}

/**
 * Phase: 3 - Dining hall
 * Summary: Open the Dining Hall B door.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The Dining Hall B doors are fully open.
 */
static void ZPOResidentEvilDC6_DiningHall(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "dh-B_door_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: dh-B_door_button");
		return;
	}

	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "Dinning_Hall-B_door01");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_door! Name: Dinning_Hall-B_door01");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("We're in! Make your way to Dining Hall B!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(door, "OnFullyOpen", ZPOResidentEvilDC6_ChamberDoors, true);
}

/**
 * Phase: 3.1 - Chamber doors
 * Summary: Open the chamber doors.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The chamber doors are fully open.
 */
static void ZPOResidentEvilDC6_ChamberDoors(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "chamber_doors_button_6");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: chamber_doors_button_6");
		return;
	}

	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "chamber_door_left_01");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_door! Name: chamber_door_left_01");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Open the chamber doors!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(door, "OnFullyOpen", ZPOResidentEvilDC6_HackDoor, true);
}

/**
 * Phase: 4 - Hack door
 * Summary: Hack the defense door.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The defense door is fully open.
 */
static void ZPOResidentEvilDC6_HackDoor(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "defense_door_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: defense_door_button");
		return;
	}

	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "defense_door");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_door! Name: defense_door");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Hack the defense door!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOResidentEvilDC6_ClearObjective, true);
	HookSingleEntityOutput(door, "OnFullyOpen", ZPOResidentEvilDC6_OpenChamber, true);
}

/**
 * Phase: 5 - Open chamber
 * Summary: Chamber bot presses the chamber button.
 * Entity: func_button
 * Bot action: Plugin command USE_ENTITY (single bot)
 * Confirmation: The chamber button is pressed.
 */
static void ZPOResidentEvilDC6_OpenChamber(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "redqueen_door_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: redqueen_door_button");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Defense door is open, open the Red Queen chamber!");

	NavBotZPSModInterface.ResetObjective();
	HookSingleEntityOutput(button, "OnPressed", ZPOResidentEvilDC6_SurviveAttack, true);
	ZPOResidentEvilDC6_SendChamberPress(button);

	s_ChamberButtonRef = EntIndexToEntRef(button);
}

static void ZPOResidentEvilDC6_CheckChamberButton()
{
	if (s_ChamberButtonRef == INVALID_ENT_REFERENCE)
	{
		return;
	}

	int button = EntRefToEntIndex(s_ChamberButtonRef);

	if (button == INVALID_ENT_REFERENCE)
	{
		s_ChamberButtonRef = INVALID_ENT_REFERENCE;
		return;
	}

	int client = GetClientOfUserId(s_ChamberBotUserId);

	if (ZPOResidentEvilDC6_GetChamberBot(client) == NULL_NAVBOT)
	{
		return;
	}

	float eye[3];
	float pos[3];
	GetClientEyePosition(client, eye);
	GetEntPropVector(button, Prop_Data, "m_vecAbsOrigin", pos);

	if (GetVectorDistance(eye, pos) > 100.0)
	{
		return;
	}

	s_ChamberButtonRef = INVALID_ENT_REFERENCE;
	AcceptEntityInput(button, "Press", client, client);
}

/**
 * Phase: 5.1 - Survive attack
 * Summary: Hold in the security room while the laser defense runs.
 * Entity: func_door_rotating
 * Bot action: MOVETO
 * Confirmation: The Red Queen chamber door starts to open.
 */
static void ZPOResidentEvilDC6_SurviveAttack(const char[] output, int caller, int activator, float delay)
{
	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door_rotating", "redqueen_door2");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_door_rotating! Name: redqueen_door2");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Lasers! Hold the security room!");

	// Security room hold point (DNA.styx: setpos -4098.32 6384.93 -511.97 eye height)
	float goal[3] = { -4098.32, 6384.93, -575.0 };
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(door, "OnOpen", ZPOResidentEvilDC6_EnterChamber, true);
}

/**
 * Phase: 6 - Enter chamber
 * Summary: Move to the Red Queen hatch.
 * Entity: info_beacon, trigger_once
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor reaches the hatch.
 */
static void ZPOResidentEvilDC6_EnterChamber(const char[] output, int caller, int activator, float delay)
{
	int beacon = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "info_beacon", "rqb");

	if (beacon == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find info_beacon! Name: rqb");
		return;
	}

	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_once", "hatch_doors_open_trigger");

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find trigger_once! Name: hatch_doors_open_trigger");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Chamber is open, get to the Red Queen!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(beacon);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(trigger, "OnTrigger", ZPOResidentEvilDC6_WaitForEMP, true);
}

/**
 * Phase: 6.1 - Wait for EMP
 * Summary: Roam until the EMP button appears.
 * Entity: point_template
 * Bot action: None (objective cleared)
 * Confirmation: The EMP button is spawned.
 */
static void ZPOResidentEvilDC6_WaitForEMP(const char[] output, int caller, int activator, float delay)
{
	int temp = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "point_template", "pb_temp");

	if (temp == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find point_template! Name: pb_temp");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Hold on, the Red Queen is rising!");

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
	HookSingleEntityOutput(temp, "OnEntitySpawned", ZPOResidentEvilDC6_InstallEMP, true);
}

/**
 * Phase: 6.2 - Install EMP
 * Summary: Install the EMP device.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The EMP button is pressed.
 */
static void ZPOResidentEvilDC6_InstallEMP(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "part_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: part_button");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Install the EMP device!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOResidentEvilDC6_WaitForShutdown, true);
}

/**
 * Phase: 6.3 - Wait for shutdown
 * Summary: Roam until the deactivate button unlocks.
 * Entity: func_button
 * Bot action: None (objective cleared)
 * Confirmation: The deactivate button is unlocked.
 */
static void ZPOResidentEvilDC6_WaitForShutdown(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "redqueens_last_words");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: redqueens_last_words");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("EMP installed, wait for the Red Queen!");

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
	HookSingleEntityOutput(button, "OnPressed", ZPOResidentEvilDC6_FindKeycard, true);
	s_LastWordsRef = EntIndexToEntRef(button);
}

static void ZPOResidentEvilDC6_CheckShutdownUnlocked()
{
	if (s_LastWordsRef == INVALID_ENT_REFERENCE)
	{
		return;
	}

	int button = EntRefToEntIndex(s_LastWordsRef);

	if (button == INVALID_ENT_REFERENCE)
	{
		s_LastWordsRef = INVALID_ENT_REFERENCE;
		return;
	}

	if (GetEntProp(button, Prop_Data, "m_bLocked") != 0)
	{
		return;
	}

	s_LastWordsRef = INVALID_ENT_REFERENCE;
	ZPOResidentEvilDC6_ShutdownRedQueen(button);
}

/**
 * Phase: 6.4 - Shutdown Red Queen
 * Summary: Deactivate the Red Queen.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The deactivate button is pressed.
 */
static void ZPOResidentEvilDC6_ShutdownRedQueen(int button)
{
	ZPOResidentEvilDC6_ChatMsgSurvivors("Shut down the Red Queen!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 7 - Find keycard
 * Summary: Find the utility access keycard.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The keycard is picked up.
 */
static void ZPOResidentEvilDC6_FindKeycard(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "keycard_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: keycard_button");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Red Queen is down, find the utility keycard!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOResidentEvilDC6_KeycardFound, true);
}

/**
 * Phase: 7.1 - Keycard found
 * Summary: Wait for the reactivate button to unlock (map unlocks it 2 s after the keycard).
 * Entity: none
 * Bot action: None (objective cleared)
 * Confirmation: 2.5 s timer.
 */
static void ZPOResidentEvilDC6_KeycardFound(const char[] output, int caller, int activator, float delay)
{
	ZPOResidentEvilDC6_ChatMsgSurvivors("Keycard found!");

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
	CreateTimer(2.5, ZPOResidentEvilDC6_ReactivatePower, _, TIMER_FLAG_NO_MAPCHANGE);
}

/**
 * Phase: 8 - Reactivate power
 * Summary: Restore power at the Red Queen console.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The reactivate button is pressed.
 */
static Action ZPOResidentEvilDC6_ReactivatePower(Handle timer)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "reactivate");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: reactivate");
		return Plugin_Stop;
	}

	// Round restarted before the timer fired: the button is locked again.
	if (GetEntProp(button, Prop_Data, "m_bLocked") != 0)
	{
		return Plugin_Stop;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Restore power at the console!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOResidentEvilDC6_PowerRestored, true);

	return Plugin_Stop;
}

/**
 * Phase: 8.1 - Power restored
 * Summary: Wait for the utility hatch to unlock (map unlocks it 1.5 s after the press).
 * Entity: none
 * Bot action: None (objective cleared)
 * Confirmation: 2 s timer.
 */
static void ZPOResidentEvilDC6_PowerRestored(const char[] output, int caller, int activator, float delay)
{
	ZPOResidentEvilDC6_ChatMsgSurvivors("Power restored, the utility hatch is opening!");

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
	CreateTimer(2.0, ZPOResidentEvilDC6_GoToHatch, _, TIMER_FLAG_NO_MAPCHANGE);
}

// MOVETO a trigger's origin and advance when it is touched.
static bool ZPOResidentEvilDC6_MoveToTrigger(int trigger, const char[] msg, EntityOutput callback)
{
	if (trigger == INVALID_ENT_REFERENCE)
	{
		return false;
	}

	float goal[3];
	GetEntPropVector(trigger, Prop_Data, "m_vecAbsOrigin", goal);

	ZPOResidentEvilDC6_ChatMsgSurvivors(msg);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(trigger, "OnStartTouch", callback, true);
	return true;
}

/**
 * Phase: 9 - Open the utility hatch
 * Summary: Open the utility hatch (use-opens floor hatch, way7) with an Open input.
 * Entity: func_door_rotating
 * Bot action: None (module opens the hatch)
 * Confirmation: The hatch is fully open.
 */
static Action ZPOResidentEvilDC6_GoToHatch(Handle timer)
{
	int hatch = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door_rotating", "utility_hatch");

	// Round restarted before the timer fired: the hatch is locked again.
	if (hatch == INVALID_ENT_REFERENCE || GetEntProp(hatch, Prop_Data, "m_bLocked") != 0)
	{
		return Plugin_Stop;
	}

	// Bots pressing the floor hatch stand in its swing and get crushed, so open it here.
	ZPOResidentEvilDC6_ChatMsgSurvivors("The utility hatch is opening!");

	HookSingleEntityOutput(hatch, "OnFullyOpen", ZPOResidentEvilDC6_DropThroughHatch, true);
	AcceptEntityInput(hatch, "Open");

	return Plugin_Stop;
}

/**
 * Phase: 9.0.1 - Drop through the hatch
 * Summary: Drop through the open utility hatch. A 40 s map timer then closes it.
 * Entity: trigger_multiple
 * Bot action: MOVETO
 * Confirmation: A player touches pre_queen_trigger.
 */
static void ZPOResidentEvilDC6_DropThroughHatch(const char[] output, int caller, int activator, float delay)
{
	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_multiple", "pre_queen_trigger");

	if (!ZPOResidentEvilDC6_MoveToTrigger(trigger, "Through the utility hatch, quickly!", ZPOResidentEvilDC6_UtilityTunnel))
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find trigger_multiple! Name: pre_queen_trigger");
	}
}

/**
 * Phase: 9.1 - Utility tunnel
 * Summary: Follow the tunnel to the next marker (way7b).
 * Entity: trigger_once
 * Bot action: MOVETO
 * Confirmation: A player touches util_sp_trigger.
 */
static void ZPOResidentEvilDC6_UtilityTunnel(const char[] output, int caller, int activator, float delay)
{
	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_once", "util_sp_trigger");

	if (!ZPOResidentEvilDC6_MoveToTrigger(trigger, "Follow the utility tunnel!", ZPOResidentEvilDC6_ToOffice))
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find trigger_once! Name: util_sp_trigger");
	}
}

/**
 * Phase: 9.2 - To the office
 * Summary: Move to the next marker (way7c).
 * Entity: trigger_once (hammerid 1274442)
 * Bot action: MOVETO
 * Confirmation: A player touches the trigger.
 */
static void ZPOResidentEvilDC6_ToOffice(const char[] output, int caller, int activator, float delay)
{
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", 1274442);

	if (!ZPOResidentEvilDC6_MoveToTrigger(trigger, "Keep moving!", ZPOResidentEvilDC6_ToVent))
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find trigger_once! Hammer ID: 1274442");
	}
}

/**
 * Phase: 9.3 - To the vent
 * Summary: Move to the vent marker (way7d).
 * Entity: trigger_once (hammerid 1366125)
 * Bot action: MOVETO
 * Confirmation: A player touches the trigger.
 */
static void ZPOResidentEvilDC6_ToVent(const char[] output, int caller, int activator, float delay)
{
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", 1366125);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find trigger_once! Hammer ID: 1366125");
		return;
	}

	// The trigger origin (-6776.5 4032.5 -306) is in the doorway, 42 units above the floor, and
	// bots stopped just short of it and got stuck. Aim at the floor of the room beyond (nav area 4854).
	float goal[3] = { -6700.0, 4032.0, -348.0 };

	ZPOResidentEvilDC6_ChatMsgSurvivors("Head for the vent!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(trigger, "OnStartTouch", ZPOResidentEvilDC6_BreakVent, true);
}

/**
 * Phase: 9.4 - Break the vent
 * Summary: Break the vent cover (OFV_BR).
 * Entity: func_breakable
 * Bot action: DESTROY_ENTITY
 * Confirmation: The vent cover breaks (skipped if already broken).
 */
static void ZPOResidentEvilDC6_BreakVent(const char[] output, int caller, int activator, float delay)
{
	int vent = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_breakable", "OFV_BR");

	if (vent == INVALID_ENT_REFERENCE)
	{
		ZPOResidentEvilDC6_ToExitHatch("", INVALID_ENT_REFERENCE, INVALID_ENT_REFERENCE, 0.0);
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Break the vent cover!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(vent);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
	HookSingleEntityOutput(vent, "OnBreak", ZPOResidentEvilDC6_ToExitHatch, true);
}

/**
 * Phase: 9.5 - To the exit hatch
 * Summary: Climb up to the exit hatch under the lab.
 * Entity: func_door_rotating
 * Bot action: MOVETO (trigger at the hatch opens it)
 * Confirmation: The exit hatch opens.
 */
static void ZPOResidentEvilDC6_ToExitHatch(const char[] output, int caller, int activator, float delay)
{
	int exitdoor = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door_rotating", "exit");

	if (exitdoor == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_door_rotating! Name: exit");
		return;
	}

	// Opening trigger for the exit hatch (trigger_once, hammerid not used: fixed position).
	float goal[3] = { -4939.0, 1757.0, -608.0 };

	ZPOResidentEvilDC6_ChatMsgSurvivors("Get to the exit hatch!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(exitdoor, "OnOpen", ZPOResidentEvilDC6_GetTVirus, true);
}

/**
 * Phase: 9.6 - Get the T-virus
 * Summary: Take the T-virus.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The T-virus button is pressed.
 */
static void ZPOResidentEvilDC6_GetTVirus(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "T-virus");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_residentevil_mov_zb_dc6: Failed to find func_button! Name: T-virus");
		return;
	}

	ZPOResidentEvilDC6_ChatMsgSurvivors("Get the T-virus!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOResidentEvilDC6_ClearObjective, true);
}
