/**
 * zpo_residentevil_mov_zb_dc6.sp
 *
 * NavBot ZPS objective support module for the zpo_residentevil_mov_zb_dc6 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.6.4
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

static bool s_bTrainStarted;
static int s_ChamberBotUserId;
static int s_ChamberButtonRef = INVALID_ENT_REFERENCE;
static float s_flZombieWaitEnd;
static float s_flNextZombieWait;

void ZPOResidentEvilDC6_Init()
{
	g_ThinkFunc = ZPOResidentEvilDC6_Think;
	s_bTrainStarted = false;
	s_ChamberBotUserId = 0;
	s_ChamberButtonRef = INVALID_ENT_REFERENCE;
	s_flZombieWaitEnd = 0.0;
	s_flNextZombieWait = 0.0;

	ZPOResidentEvilDC6_HackPanel();
}

void ZPOResidentEvilDC6_Think()
{
	ZPOResidentEvilDC6_HoldZombies();
	ZPOResidentEvilDC6_CheckChamberButton();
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
 * Confirmation: The Dining Hall B doors start to open.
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
	HookSingleEntityOutput(door, "OnOpen", ZPOResidentEvilDC6_ChamberDoors, true);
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
 * Summary: Roam while the laser defense runs.
 * Entity: none
 * Bot action: None (ResetObjective)
 * Confirmation: none yet (last phase).
 */
static void ZPOResidentEvilDC6_SurviveAttack(const char[] output, int caller, int activator, float delay)
{
	ZPOResidentEvilDC6_ChatMsgSurvivors("Lasers! Survive the attack!");

	NavBotZPSModInterface.ResetObjective();
}
