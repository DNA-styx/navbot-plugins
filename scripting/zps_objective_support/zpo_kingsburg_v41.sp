/**
 * zpo_kingsburg_v41.sp
 *
 * NavBot ZPS objective support module for the zpo_kingsburg_v41 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.3.21
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

static int s_TracksBrushRef;
static int s_GatherButtonRef;
static float s_GatherEnd;
static int s_WheelBeaconRef;
static int s_DoorButtonRef;
static int s_DoorButtonBot;
static bool s_Refuelling;
static int s_CarriedCanRef;
static float s_SearchTime;
static float s_BoardingEnd;
static int s_RadioButtonRef;
static bool s_RadioReached;
static float s_RadioTime;
static float s_PlatformTime;
static int s_TrainDoorRef;
static int s_TrainTriggerRef;
static float s_TrainOpenTime;
static bool s_Boarding;

void ZPOKingsburgV41_Init()
{
	g_ThinkFunc = ZPOKingsburgV41_Think;
	s_TracksBrushRef = INVALID_ENT_REFERENCE;
	s_GatherButtonRef = INVALID_ENT_REFERENCE;
	s_WheelBeaconRef = INVALID_ENT_REFERENCE;
	s_DoorButtonRef = INVALID_ENT_REFERENCE;
	s_Refuelling = false;
	s_BoardingEnd = 0.0;
	s_RadioButtonRef = INVALID_ENT_REFERENCE;
	s_PlatformTime = 0.0;
	s_TrainDoorRef = INVALID_ENT_REFERENCE;

	ZPOKingsburgV41_DefendGenerators();
}

void ZPOKingsburgV41_Think()
{
	ZPOKingsburgV41_CheckTracksOpen();
	ZPOKingsburgV41_CheckGathered();
	ZPOKingsburgV41_CheckWheelBeacon();
	ZPOKingsburgV41_CheckDoorButton();
	ZPOKingsburgV41_CheckGasCans();
	ZPOKingsburgV41_CheckBoarding();
	ZPOKingsburgV41_CheckRadioReached();
	ZPOKingsburgV41_CheckPlatform();
	ZPOKingsburgV41_CheckTrainDoors();
}

static bool ZPOKingsburgV41_IsLivingSurvivor(int client)
{
	return IsClientInGame(client) && GetClientTeam(client) == 2 && IsPlayerAlive(client);
}

static float ZPOKingsburgV41_SurvivorShareNear(const float position[3], float radius, float maxY = 16384.0)
{
	int alive = 0;
	int near = 0;

	for (int client = 1; client <= MaxClients; client++)
	{
		if (!ZPOKingsburgV41_IsLivingSurvivor(client))
		{
			continue;
		}

		float origin[3];
		GetClientAbsOrigin(client, origin);
		alive++;

		if (origin[1] <= maxY && GetVectorDistance(origin, position) <= radius)
		{
			near++;
		}
	}

	return alive > 0 ? float(near) / float(alive) : 0.0;
}

static void ZPOKingsburgV41_ChatMsgSurvivors(const char[] msg)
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
 * Phase: 0 - Defend generators
 * Summary: Wait for the tracks or the tunnel to open.
 * Entity: func_brush, func_door
 * Bot action: none
 * Confirmation: The brush blocking the tracks is no longer solid, or the tunnel door is fully open.
 */
static void ZPOKingsburgV41_DefendGenerators()
{
	int brush = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_brush", "noneshallpass");

	if (brush == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the noneshallpass func_brush!");
		return;
	}

	int door = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door", "SpookyStuff");

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the SpookyStuff func_door!");
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("Defend the generators!");

	s_TracksBrushRef = EntIndexToEntRef(brush);
	HookSingleEntityOutput(door, "OnFullyOpen", ZPOKingsburgV41_GatherAtShutters, true);
}

static void ZPOKingsburgV41_CheckTracksOpen()
{
	const int notSolid = 0x0004; // FSOLID_NOT_SOLID
	int brush = EntRefToEntIndex(s_TracksBrushRef);

	if (brush != INVALID_ENT_REFERENCE && (GetEntProp(brush, Prop_Data, "m_usSolidFlags") & notSolid) != 0)
	{
		s_TracksBrushRef = INVALID_ENT_REFERENCE;
		ZPOKingsburgV41_WalkToStation("", -1, -1, 0.0);
	}
}

/**
 * Phase: 1a - Walk to station
 * Summary: Follow the tracks to the next station.
 * Entity: info_beacon
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor reaches the station.
 */
static void ZPOKingsburgV41_WalkToStation(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 14658181;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", hammerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		ZPOKingsburgV41_FindGasCan("", -1, -1, 0.0);
		return;
	}

	int beacon = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "info_beacon", "WalkBeacon");

	if (beacon == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the WalkBeacon info_beacon!");
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("Walk down the tracks to the next station!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(beacon);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(trigger, "OnStartTouch", ZPOKingsburgV41_FindGasCan, true);
}

static const float s_Shelter[3] = { 4402.0, 1985.0, -61.0 };

/**
 * Phase: 1b - Gather at shutters
 * Summary: Enter the tunnel and gather by the shutter button.
 * Entity: func_button
 * Bot action: MOVETO
 * Confirmation: Most living survivors are in the shelter, or the gather time is over.
 */
static void ZPOKingsburgV41_GatherAtShutters(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 15139582;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the shutter func_button! Hammer ID: %i", hammerid);
		return;
	}

	// 1 is TS_AT_BOTTOM: the button has not been pressed.
	if (GetEntProp(button, Prop_Data, "m_toggle_state") != 1)
	{
		ZPOKingsburgV41_WaitForDoor(output, caller, activator, delay);
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("The tunnel is open, gather by the shutter button!");

	s_GatherButtonRef = EntIndexToEntRef(button);
	s_GatherEnd = GetGameTime() + 60.0;

	CanAllBotsReachGoal(s_Shelter);
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(s_Shelter);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(button, "OnPressed", ZPOKingsburgV41_WaitForDoor, true);
	SDKHook(button, SDKHook_Use, ZPOKingsburgV41_OnShutterButtonUse);
}

// Only players can press the button while the survivors gather.
static Action ZPOKingsburgV41_OnShutterButtonUse(int button, int activator, int caller, UseType type, float value)
{
	if (EntRefToEntIndex(s_GatherButtonRef) != button)
	{
		return Plugin_Continue;
	}

	return activator >= 1 && activator <= MaxClients && IsFakeClient(activator) ? Plugin_Handled : Plugin_Continue;
}

static void ZPOKingsburgV41_CheckGathered()
{
	const float radius = 300.0;
	const float shutterY = 2100.0;
	int button = EntRefToEntIndex(s_GatherButtonRef);

	if (button != INVALID_ENT_REFERENCE && (GetGameTime() >= s_GatherEnd || ZPOKingsburgV41_SurvivorShareNear(s_Shelter, radius, shutterY) > 0.5))
	{
		s_GatherButtonRef = INVALID_ENT_REFERENCE;
		ZPOKingsburgV41_CloseShutters(button);
	}
}

/**
 * Phase: 2b - Close shutters
 * Summary: Press the shutter button.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The button is pressed.
 */
static void ZPOKingsburgV41_CloseShutters(int button)
{
	ZPOKingsburgV41_ChatMsgSurvivors("Close the shutters!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 3b - Wait for door
 * Summary: Wait by the shutter button until the door to the lower level is open enough to crouch under.
 * Entity: func_door, info_beacon
 * Bot action: MOVETO
 * Confirmation: The power wheel beacon turns on, 45 seconds after the shutter button is pressed.
 */
static void ZPOKingsburgV41_WaitForDoor(const char[] output, int caller, int activator, float delay)
{
	s_GatherButtonRef = INVALID_ENT_REFERENCE;

	const int hammerid = 15139630;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", hammerid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the lower level func_door! Hammer ID: %i", hammerid);
		return;
	}

	// 0 is TS_AT_TOP: the door has finished opening.
	if (GetEntProp(door, Prop_Data, "m_toggle_state") == 0)
	{
		ZPOKingsburgV41_TurnPowerWheel();
		return;
	}

	int beacon = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "info_beacon", "SubwayBeacon");

	if (beacon == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the SubwayBeacon info_beacon!");
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("Shutters closing, hold here until the door opens!");

	s_WheelBeaconRef = EntIndexToEntRef(beacon);

	CanAllBotsReachGoal(s_Shelter);
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(s_Shelter);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
}

// info_beacon has no outputs.
static void ZPOKingsburgV41_CheckWheelBeacon()
{
	int beacon = EntRefToEntIndex(s_WheelBeaconRef);

	if (beacon == INVALID_ENT_REFERENCE || !GetEntProp(beacon, Prop_Data, "m_bIsOn", 1))
	{
		return;
	}

	s_WheelBeaconRef = INVALID_ENT_REFERENCE;
	ZPOKingsburgV41_TurnPowerWheel();
}

/**
 * Phase: 4b - Turn power wheel
 * Summary: Hold the power wheel turned while a teammate presses the door button.
 * Entity: momentary_rot_button, func_button
 * Bot action: USE_BUTTON
 * Confirmation: The door button is pressed.
 */
static void ZPOKingsburgV41_TurnPowerWheel()
{
	int wheel = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "momentary_rot_button", "Merry");

	if (wheel == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the Merry momentary_rot_button!");
		return;
	}

	int doorButton = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "GoldenGates");

	if (doorButton == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the GoldenGates func_button!");
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("Hold the power wheel, and someone press the door button!");

	s_DoorButtonRef = EntIndexToEntRef(doorButton);
	s_DoorButtonBot = 0;

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(wheel);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(doorButton, "OnPressed", ZPOKingsburgV41_BreakTunnelExit, true);
}

/**
 * Keeps one survivor bot at the door button while the others turn the power wheel.
 */
static void ZPOKingsburgV41_CheckDoorButton()
{
	int doorButton = EntRefToEntIndex(s_DoorButtonRef);

	if (doorButton == INVALID_ENT_REFERENCE)
	{
		return;
	}

	// The power wheel and the door button need two survivors.
	if (ZPOKingsburgV41_CountSurvivors() < 2)
	{
		s_DoorButtonRef = INVALID_ENT_REFERENCE;
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
		NavBotZPSModInterface.ResetObjective();
		return;
	}

	int presser = GetClientOfUserId(s_DoorButtonBot);

	if (presser == 0 || !ZPOKingsburgV41_IsLivingSurvivor(presser))
	{
		presser = ZPOKingsburgV41_PickDoorButtonBot(doorButton);
		s_DoorButtonBot = presser == 0 ? 0 : GetClientUserId(presser);
	}

	if (presser == 0)
	{
		return;
	}

	NavBot bot = NavBotManager.GetNavBotByIndex(presser);
	bot.SendPluginCommand(NAVBOT_PLUGINCMD_USE_ENTITY, doorButton);
}

static int ZPOKingsburgV41_CountSurvivors()
{
	int alive = 0;

	for (int client = 1; client <= MaxClients; client++)
	{
		if (ZPOKingsburgV41_IsLivingSurvivor(client))
		{
			alive++;
		}
	}

	return alive;
}

/**
 * Returns the living survivor bot nearest to the door button.
 * Returns 0 if a player is already there, or if nobody would be left for the power wheel.
 */
static int ZPOKingsburgV41_PickDoorButtonBot(int doorButton)
{
	int wheel = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "momentary_rot_button", "Merry");

	if (wheel == INVALID_ENT_REFERENCE)
	{
		return 0;
	}

	const float playerRadius = 120.0;
	float wheelPosition[3];
	float buttonPosition[3];
	GetEntPropVector(wheel, Prop_Data, "m_vecAbsOrigin", wheelPosition);
	GetEntPropVector(doorButton, Prop_Data, "m_vecAbsOrigin", buttonPosition);

	int bots = 0;
	int nearest = 0;
	float nearestDistance = 0.0;
	bool playerAtWheel = false;

	for (int client = 1; client <= MaxClients; client++)
	{
		if (!ZPOKingsburgV41_IsLivingSurvivor(client))
		{
			continue;
		}

		float origin[3];
		GetClientAbsOrigin(client, origin);
		float distance = GetVectorDistance(origin, buttonPosition);

		if (!NavBotManager.IsNavBot(client))
		{
			if (distance <= playerRadius)
			{
				return 0;
			}

			if (GetVectorDistance(origin, wheelPosition) <= playerRadius)
			{
				playerAtWheel = true;
			}

			continue;
		}

		bots++;

		if (nearest == 0 || distance < nearestDistance)
		{
			nearest = client;
			nearestDistance = distance;
		}
	}

	if (bots < 2 && !playerAtWheel)
	{
		return 0;
	}

	return nearest;
}

/**
 * Phase: 5b - Break tunnel exit
 * Summary: Break out of the tunnel.
 * Entity: func_breakable
 * Bot action: DESTROY_ENTITY
 * Confirmation: The exit breaks.
 */
static void ZPOKingsburgV41_BreakTunnelExit(const char[] output, int caller, int activator, float delay)
{
	s_DoorButtonRef = INVALID_ENT_REFERENCE;

	const int hammerid = 15155699;
	int tunnelExit = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", hammerid);

	if (tunnelExit == INVALID_ENT_REFERENCE)
	{
		ZPOKingsburgV41_WalkToStation("", -1, -1, 0.0);
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("The doors are open, break out of the tunnel!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(tunnelExit);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
	HookSingleEntityOutput(tunnelExit, "OnBreak", ZPOKingsburgV41_WalkToStation, true);
}

/**
 * Phase: 2 - Find gas can
 * Summary: Find a gas can for the cable car.
 * Entity: item_deliver
 * Bot action: FIND_ITEM
 * Confirmation: A bot carries a gas can.
 */
static void ZPOKingsburgV41_FindGasCan(const char[] output, int caller, int activator, float delay)
{
	if (!s_Refuelling)
	{
		int counter = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_case", "ebdiscologicpick");

		if (counter == INVALID_ENT_REFERENCE)
		{
			LogError("zpo_kingsburg_v41: Failed to find the ebdiscologicpick logic_case!");
			return;
		}

		ZPOKingsburgV41_ChatMsgSurvivors("Find gas cans for the cable car!");

		s_Refuelling = true;
		HookSingleEntityOutput(counter, "OnCase07", ZPOKingsburgV41_BoardCableCar, true);
	}

	s_CarriedCanRef = INVALID_ENT_REFERENCE;
	s_SearchTime = GetGameTime();

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID("GasCan");
	NavBotZPSModInterface.SetObjectiveDetectionRadius(999999.0);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);
}

static void ZPOKingsburgV41_CheckGasCans()
{
	if (!s_Refuelling)
	{
		return;
	}

	int can = EntRefToEntIndex(s_CarriedCanRef);

	if (can != INVALID_ENT_REFERENCE && ZPOKingsburgV41_IsCarriedByBot(can))
	{
		return;
	}

	can = INVALID_ENT_REFERENCE;

	while ((can = FindNamedEntityOfClassname(can, "item_deliver", "GasCan")) != INVALID_ENT_REFERENCE)
	{
		if (ZPOKingsburgV41_IsCarriedByBot(can))
		{
			ZPOKingsburgV41_DeliverGasCan(can);
			return;
		}
	}

	if (s_CarriedCanRef != INVALID_ENT_REFERENCE)
	{
		ZPOKingsburgV41_FindGasCan("", -1, -1, 0.0);
	}
	else if (GetGameTime() - s_SearchTime >= 30.0)
	{
		s_SearchTime = GetGameTime();
		ZPOKingsburgV41_ClearCanCrowds();
	}
}

/**
 * NavBot sends every bot to the same gas can, and a crowd round it stops anyone from picking it up.
 * Leaves the nearest bot at each can and sends the others to the cable car.
 */
static void ZPOKingsburgV41_ClearCanCrowds()
{
	const float crowdRadius = 100.0;
	float cableCar[3] = { 5032.0, -1425.0, -30.0 };
	int can = INVALID_ENT_REFERENCE;

	while ((can = FindNamedEntityOfClassname(can, "item_deliver", "GasCan")) != INVALID_ENT_REFERENCE)
	{
		if (GetEntPropEnt(can, Prop_Send, "m_hOwner") != INVALID_ENT_REFERENCE)
		{
			continue;
		}

		float position[3];
		GetEntPropVector(can, Prop_Data, "m_vecAbsOrigin", position);

		int nearest = 0;
		float nearestDistance = crowdRadius;

		for (int client = 1; client <= MaxClients; client++)
		{
			float distance = ZPOKingsburgV41_BotDistance(client, position);

			if (distance >= 0.0 && distance < nearestDistance)
			{
				nearest = client;
				nearestDistance = distance;
			}
		}

		for (int client = 1; client <= MaxClients; client++)
		{
			float distance = ZPOKingsburgV41_BotDistance(client, position);

			if (client == nearest || distance < 0.0 || distance >= crowdRadius)
			{
				continue;
			}

			NavBot bot = NavBotManager.GetNavBotByIndex(client);
			bot.SendPluginCommand(NAVBOT_PLUGINCMD_MOVE_TO, cableCar);
		}
	}
}

// Returns -1.0 if the client is not a living survivor bot.
static float ZPOKingsburgV41_BotDistance(int client, const float position[3])
{
	if (!ZPOKingsburgV41_IsLivingSurvivor(client) || !NavBotManager.IsNavBot(client))
	{
		return -1.0;
	}

	float origin[3];
	GetClientAbsOrigin(client, origin);
	return GetVectorDistance(origin, position);
}

static bool ZPOKingsburgV41_IsCarriedByBot(int can)
{
	int owner = GetEntPropEnt(can, Prop_Send, "m_hOwner");

	return owner > 0 && owner <= MaxClients && IsClientInGame(owner) && IsPlayerAlive(owner) && NavBotManager.IsNavBot(owner);
}

/**
 * Phase: 3 - Deliver gas can
 * Summary: Drop the gas can at the cable car.
 * Entity: item_deliver, info_beacon
 * Bot action: DROP_ITEM
 * Confirmation: The cable car has all its fuel.
 */
static void ZPOKingsburgV41_DeliverGasCan(int can)
{
	int beacon = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "info_beacon", "IBfillupgen");

	if (beacon == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the IBfillupgen info_beacon!");
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("We have a gas can, take it to the cable car!");

	s_CarriedCanRef = EntIndexToEntRef(can);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID("GasCan");
	NavBotZPSModInterface.SetObjectiveItemUseTarget(beacon);
	// The target entity lets the carrier recognise the gas can in its inventory.
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(can);
	NavBotZPSModInterface.SetObjectiveDetectionRadius(100.0);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DROP_ITEM);
}

/**
 * Phase: 4 - Board cable car
 * Summary: Get in the cable car.
 * Entity: path_track
 * Bot action: MOVETO
 * Confirmation: The boarding time is over.
 */
static void ZPOKingsburgV41_BoardCableCar(const char[] output, int caller, int activator, float delay)
{
	s_Refuelling = false;

	int topStop = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "liftupdownpath1");

	if (topStop == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the liftupdownpath1 path_track!");
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("The cable car has fuel, get in!");

	s_BoardingEnd = GetGameTime() + 15.0;

	float goal[3] = { 5032.0, -1425.0, -30.0 };
	CanAllBotsReachGoal(goal);
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	HookSingleEntityOutput(topStop, "OnPass", ZPOKingsburgV41_ProtectGuard, true);
}

static void ZPOKingsburgV41_CheckBoarding()
{
	if (s_BoardingEnd > 0.0 && GetGameTime() >= s_BoardingEnd)
	{
		s_BoardingEnd = 0.0;
		ZPOKingsburgV41_RideCableCar();
	}
}

/**
 * Phase: 5 - Ride cable car
 * Summary: Send the cable car up.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The cable car reaches the top.
 */
static void ZPOKingsburgV41_RideCableCar()
{
	const int hammerid = 14446077;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the cable car func_button! Hammer ID: %i", hammerid);
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("Going up!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 6 - Protect guard
 * Summary: Stay with the guard until he opens the hatch.
 * Entity: prop_dynamic
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The hatch breaks.
 */
static void ZPOKingsburgV41_ProtectGuard(const char[] output, int caller, int activator, float delay)
{
	s_BoardingEnd = 0.0;

	int trainRelay = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_relay", "LRending");

	if (trainRelay == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the LRending logic_relay!");
		return;
	}

	HookSingleEntityOutput(trainRelay, "OnTrigger", ZPOKingsburgV41_GoToTrain, true);

	int hatch = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_breakable", "breakmehatch");

	if (hatch == INVALID_ENT_REFERENCE)
	{
		ZPOKingsburgV41_UseRadio("", -1, -1, 0.0);
		return;
	}

	int guard = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "prop_dynamic", "UKRG");

	if (guard == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the UKRG prop_dynamic!");
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("Go to the firewatch tower and protect the guard!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(guard);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(hatch, "OnBreak", ZPOKingsburgV41_UseRadio, true);
}

static const float s_RadioRoom[3] = { 1490.0, -1990.0, 1035.0 };

/**
 * Phase: 7 - Use radio
 * Summary: Climb up to the radio and turn it on.
 * Entity: func_button, filter_activator_team
 * Bot action: MOVETO, USE_BUTTON
 * Confirmation: A survivor turns on the radio.
 */
static void ZPOKingsburgV41_UseRadio(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "yuradio");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the yuradio func_button!");
		return;
	}

	const int hammerid = 13940078;
	int filter = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "filter_activator_team", hammerid);

	if (filter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the radio filter_activator_team! Hammer ID: %i", hammerid);
		return;
	}

	s_PlatformTime = 0.0;
	ZPOKingsburgV41_ChatMsgSurvivors("The hatch is open, use the radio!");

	// NavBot can take 2 seconds to see that the hatch is gone.
	s_RadioTime = GetGameTime() + 3.0;
	s_RadioButtonRef = EntIndexToEntRef(button);
	HookSingleEntityOutput(filter, "OnPass", ZPOKingsburgV41_DefendRadio, true);
}

// The button is only used once a survivor is in the radio room.
static void ZPOKingsburgV41_SetRadioObjective(int button)
{
	NavBotZPSModInterface.ResetObjective();

	if (s_RadioReached)
	{
		NavBotZPSModInterface.SetObjectiveUseButton(button);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	}
	else
	{
		NavBotZPSModInterface.SetObjectiveMoveGoal(s_RadioRoom);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	}
}

static void ZPOKingsburgV41_CheckRadioReached()
{
	int button = EntRefToEntIndex(s_RadioButtonRef);

	if (button == INVALID_ENT_REFERENCE || GetGameTime() < s_RadioTime)
	{
		return;
	}

	bool reached = ZPOKingsburgV41_SurvivorShareNear(s_RadioRoom, 100.0) > 0.0;

	if (s_RadioTime != 0.0 || reached != s_RadioReached)
	{
		s_RadioTime = 0.0;
		s_RadioReached = reached;
		ZPOKingsburgV41_SetRadioObjective(button);
	}
}

/**
 * Phase: 8 - Defend radio
 * Summary: Keep the zombies off the radio.
 * Entity: prop_dynamic, filter_activator_team
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The train arrives, or a zombie turns off the radio.
 */
static void ZPOKingsburgV41_DefendRadio(const char[] output, int caller, int activator, float delay)
{
	s_RadioButtonRef = INVALID_ENT_REFERENCE;

	const int hammerid = 12939139;
	int radio = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_dynamic", hammerid);

	if (radio == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the radio prop_dynamic! Hammer ID: %i", hammerid);
		return;
	}

	const int filterid = 13940097;
	int filter = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "filter_activator_team", filterid);

	if (filter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the radio filter_activator_team! Hammer ID: %i", filterid);
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("The radio is on, defend it!");

	s_PlatformTime = GetGameTime();

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(radio);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
	HookSingleEntityOutput(filter, "OnPass", ZPOKingsburgV41_UseRadio, true);
}

/**
 * Sends the bots that are not up at the radio to the platform while the radio is on.
 * The train leaves 45 seconds after it is called, the walk down from the radio takes longer.
 */
static void ZPOKingsburgV41_CheckPlatform()
{
	if (s_PlatformTime == 0.0 || GetGameTime() < s_PlatformTime)
	{
		return;
	}

	s_PlatformTime = GetGameTime() + 5.0;

	const float radioFloor = 700.0;
	float platform[3] = { 3890.0, -1980.0, -37.0 };

	for (int client = 1; client <= MaxClients; client++)
	{
		if (ZPOKingsburgV41_BotDistance(client, platform) < 100.0)
		{
			continue;
		}

		float origin[3];
		GetClientAbsOrigin(client, origin);

		if (origin[2] < radioFloor)
		{
			NavBot bot = NavBotManager.GetNavBotByIndex(client);
			bot.SendPluginCommand(NAVBOT_PLUGINCMD_MOVE_TO, platform);
		}
	}
}

/**
 * Phase: 9 - Go to train
 * Summary: Go back down to the platform. The train doors open while someone is there.
 * Entity: func_door_rotating, trigger_multiple
 * Bot action: MOVETO
 * Confirmation: The train doors have been open for 3 seconds.
 */
static void ZPOKingsburgV41_GoToTrain(const char[] output, int caller, int activator, float delay)
{
	s_RadioButtonRef = INVALID_ENT_REFERENCE;

	const int doorid = 11059252;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door_rotating", doorid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the train func_door_rotating! Hammer ID: %i", doorid);
		return;
	}

	const int triggerid = 13300226;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_multiple", triggerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_kingsburg_v41: Failed to find the train trigger_multiple! Hammer ID: %i", triggerid);
		return;
	}

	ZPOKingsburgV41_ChatMsgSurvivors("The train is waiting, go to the platform!");

	s_TrainDoorRef = EntIndexToEntRef(door);
	s_TrainTriggerRef = EntIndexToEntRef(trigger);
	s_TrainOpenTime = 0.0;
	s_Boarding = false;

	ZPOKingsburgV41_WaitOnPlatform();
}

static void ZPOKingsburgV41_WaitOnPlatform()
{
	float goal[3] = { 3890.0, -1980.0, -37.0 };
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
}

/**
 * Sends the bots on board once the doors are open, and back to the platform if they shut again.
 * NavBot can take 2 seconds to see that a door has opened. The map removes the trigger when the train is about to leave.
 */
static void ZPOKingsburgV41_CheckTrainDoors()
{
	int door = EntRefToEntIndex(s_TrainDoorRef);

	if (door == INVALID_ENT_REFERENCE || EntRefToEntIndex(s_TrainTriggerRef) == INVALID_ENT_REFERENCE)
	{
		return;
	}

	bool open = GetEntProp(door, Prop_Data, "m_toggle_state") == 0;

	if (!open)
	{
		s_TrainOpenTime = 0.0;

		if (s_Boarding)
		{
			s_Boarding = false;
			ZPOKingsburgV41_WaitOnPlatform();
		}

		return;
	}

	if (s_TrainOpenTime == 0.0)
	{
		s_TrainOpenTime = GetGameTime();
	}
	else if (!s_Boarding && GetGameTime() - s_TrainOpenTime >= 3.0)
	{
		s_Boarding = true;
		s_PlatformTime = 0.0;
		ZPOKingsburgV41_BoardTrain();
	}
}

/**
 * Phase: 10 - Board train
 * Summary: Get on the train.
 * Entity: none
 * Bot action: MOVETO
 * Confirmation: The train leaves.
 */
static void ZPOKingsburgV41_BoardTrain()
{
	ZPOKingsburgV41_ChatMsgSurvivors("The doors are open, get on the train!");

	float goal[3] = { 3793.0, -1981.0, -17.0 };
	CanAllBotsReachGoal(goal);
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
}
