/**
 * zpo_athenaeum_v31.sp
 *
 * NavBot ZPS objective support module for the zpo_athenaeum_v31 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.6.0
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

enum ZPOAthenaeumV31_Phase
{
	ZPOAthenaeumV31_Phase_Tracks = 0,
	ZPOAthenaeumV31_Phase_Supplies,
	ZPOAthenaeumV31_Phase_Guard,
	ZPOAthenaeumV31_Phase_Station,
	ZPOAthenaeumV31_Phase_Train
};

static ZPOAthenaeumV31_Phase s_CurrentPhase;
static bool s_bTracksCleared;
static NavBotZPSObjectiveTypes s_SupplyObjective;
static float s_flNextSupplyCheck;

void ZPOAthenaeumV31_Init()
{
	g_ThinkFunc = ZPOAthenaeumV31_Think;

	s_CurrentPhase = ZPOAthenaeumV31_Phase_Tracks;
	s_bTracksCleared = false;
	s_SupplyObjective = NAVBOT_ZPS_OBJECTIVE_NONE;
	s_flNextSupplyCheck = 0.0;

	ZPOAthenaeumV31_ClearTracks();
}

void ZPOAthenaeumV31_Think()
{
	if (s_CurrentPhase == ZPOAthenaeumV31_Phase_Supplies && GetGameTime() >= s_flNextSupplyCheck)
	{
		s_flNextSupplyCheck = GetGameTime() + 0.5;
		ZPOAthenaeumV31_UpdateSupplies();
	}
}

static void ZPOAthenaeumV31_ChatMsgSurvivors(const char[] msg)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}
}

// Searches for supply boxes while none is carried, delivers one to the train
// while one is carried, and stops once all boxes are gone.
static void ZPOAthenaeumV31_UpdateSupplies()
{
	bool anyLeft = false;
	bool carried = false;
	int box = INVALID_ENT_REFERENCE;

	while ((box = FindEntityByClassname(box, "item_deliver")) != INVALID_ENT_REFERENCE)
	{
		char itemid[32];
		GetEntPropString(box, Prop_Data, "m_strItemID", itemid, sizeof(itemid));

		if (strcmp(itemid, "supplies") != 0)
		{
			continue;
		}

		anyLeft = true;

		if (GetEntPropEnt(box, Prop_Send, "m_hOwner") != -1)
		{
			carried = true;
			break;
		}
	}

	if (!anyLeft)
	{
		if (s_SupplyObjective != NAVBOT_ZPS_OBJECTIVE_NONE)
		{
			s_SupplyObjective = NAVBOT_ZPS_OBJECTIVE_NONE;
			NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
			NavBotZPSModInterface.ResetObjective();
		}

		return;
	}

	if (carried && s_SupplyObjective != NAVBOT_ZPS_OBJECTIVE_DROP_ITEM)
	{
		int receiver = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_itemreceiver", "supplyreceiver");

		if (receiver == INVALID_ENT_REFERENCE)
		{
			LogError("zpo_athenaeum_v31: Failed to find supplyreceiver trigger_itemreceiver!");
			return;
		}

		s_SupplyObjective = NAVBOT_ZPS_OBJECTIVE_DROP_ITEM;

		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveItemSearchID("supplies");
		NavBotZPSModInterface.SetObjectiveItemUseTarget(receiver);
		NavBotZPSModInterface.SetObjectiveDetectionRadius(96.0);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DROP_ITEM);
	}
	else if (!carried && s_SupplyObjective != NAVBOT_ZPS_OBJECTIVE_FIND_ITEM)
	{
		s_SupplyObjective = NAVBOT_ZPS_OBJECTIVE_FIND_ITEM;

		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveItemSearchID("supplies");
		NavBotZPSModInterface.SetObjectiveDetectionRadius(5000.0);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);
	}
}

static void ZPOAthenaeumV31_OnMetalBroken(const char[] output, int caller, int activator, float delay)
{
	ZPOAthenaeumV31_TargetNextMetal(caller);
}

// Sends bots to break whichever metal obstacle is still on the tracks.
// OnBreak fires before the broken prop is removed, so it is skipped.
static void ZPOAthenaeumV31_TargetNextMetal(int skip)
{
	if (s_bTracksCleared || (s_CurrentPhase != ZPOAthenaeumV31_Phase_Tracks && s_CurrentPhase != ZPOAthenaeumV31_Phase_Station))
	{
		return;
	}

	int metal = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "prop_physics_multiplayer", "wmonemetal");

	if (metal == INVALID_ENT_REFERENCE || metal == skip)
	{
		metal = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "prop_physics_multiplayer", "wmtwometal");
	}

	if (metal == INVALID_ENT_REFERENCE || metal == skip)
	{
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
		NavBotZPSModInterface.ResetObjective();
		return;
	}

	HookSingleEntityOutput(metal, "OnBreak", ZPOAthenaeumV31_OnMetalBroken, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(metal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
}

// The track counter is watched from round start: it moves the module on to
// the supplies, or to boarding if the guard is already at the station.
static void ZPOAthenaeumV31_OnTracksCleared(const char[] output, int caller, int activator, float delay)
{
	s_bTracksCleared = true;

	if (s_CurrentPhase == ZPOAthenaeumV31_Phase_Station)
	{
		ZPOAthenaeumV31_BoardTrain();
	}
	else if (s_CurrentPhase == ZPOAthenaeumV31_Phase_Tracks)
	{
		ZPOAthenaeumV31_CollectSupplies();
	}
}

/**
 * Phase: 0 - Clear the tracks
 * Summary: Break the two metal obstacles on the tracks.
 * Entity: prop_physics_multiplayer, math_counter
 * Bot action: DESTROY_ENTITY
 * Confirmation: The track counter reaches its maximum.
 */
static void ZPOAthenaeumV31_ClearTracks()
{
	int counter = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "MTrain");

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_athenaeum_v31: Failed to find MTrain math_counter!");
		return;
	}

	int tracks = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "wtracksm");

	if (tracks == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_athenaeum_v31: Failed to find wtracksm math_counter!");
		return;
	}

	HookSingleEntityOutput(counter, "OnHitMax", ZPOAthenaeumV31_ReachGuard, true);
	HookSingleEntityOutput(tracks, "OnHitMax", ZPOAthenaeumV31_OnTracksCleared, true);

	ZPOAthenaeumV31_ChatMsgSurvivors("Clear the tracks!");

	ZPOAthenaeumV31_TargetNextMetal(INVALID_ENT_REFERENCE);
}

/**
 * Phase: 1 - Collect supplies
 * Summary: Deliver the grey supply boxes until the area is secured.
 * Entity: item_deliver, trigger_itemreceiver
 * Bot action: FIND_ITEM, then DROP_ITEM at the train
 * Confirmation: The zombie kill counter reaches its maximum.
 */
static void ZPOAthenaeumV31_CollectSupplies()
{
	ZPOAthenaeumV31_ChatMsgSurvivors("Tracks clear! Collect the grey supply boxes and bring them to the train!");

	s_CurrentPhase = ZPOAthenaeumV31_Phase_Supplies;
	s_SupplyObjective = NAVBOT_ZPS_OBJECTIVE_FIND_ITEM;

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID("supplies");
	NavBotZPSModInterface.SetObjectiveDetectionRadius(5000.0);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);
}

/**
 * Phase: 2 - Reach the guard
 * Summary: Go to the royal guard in the library.
 * Entity: trigger_once
 * Bot action: MOVETO
 * Confirmation: A survivor touches the guard trigger.
 */
static void ZPOAthenaeumV31_ReachGuard(const char[] output, int caller, int activator, float delay)
{
	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_once", "TriggerGuardFast");

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_athenaeum_v31: Failed to find TriggerGuardFast trigger_once!");
		return;
	}

	HookSingleEntityOutput(trigger, "OnStartTouch", ZPOAthenaeumV31_EscortGuard, true);

	ZPOAthenaeumV31_ChatMsgSurvivors("Area secured! Find the royal guard in the library!");

	s_CurrentPhase = ZPOAthenaeumV31_Phase_Guard;

	float goal[3] = { -141.5, -384.0, 41.5 };
	CanAllBotsReachGoal(goal);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
}

/**
 * Phase: 3 - Escort the guard
 * Summary: Follow the royal guard to the station.
 * Entity: prop_dynamic, path_track
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The guard reaches the station platform.
 */
static void ZPOAthenaeumV31_EscortGuard(const char[] output, int caller, int activator, float delay)
{
	int guard = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "prop_dynamic", "UKRG");

	if (guard == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_athenaeum_v31: Failed to find UKRG prop_dynamic!");
		return;
	}

	int platform = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "GPath40");

	if (platform == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_athenaeum_v31: Failed to find GPath40 path_track!");
		return;
	}

	HookSingleEntityOutput(platform, "OnPass", ZPOAthenaeumV31_GuardAtStation, true);

	ZPOAthenaeumV31_ChatMsgSurvivors("Escort the royal guard to the station!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(guard);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 4 - Guard at the station
 * Summary: Finish clearing the tracks if they are still blocked.
 * Entity: prop_physics_multiplayer, math_counter
 * Bot action: DESTROY_ENTITY, or none if the tracks are clear
 * Confirmation: The track counter reaches its maximum.
 */
static void ZPOAthenaeumV31_GuardAtStation(const char[] output, int caller, int activator, float delay)
{
	s_CurrentPhase = ZPOAthenaeumV31_Phase_Station;

	if (s_bTracksCleared)
	{
		ZPOAthenaeumV31_BoardTrain();
		return;
	}

	ZPOAthenaeumV31_ChatMsgSurvivors("Clear the tracks!");

	ZPOAthenaeumV31_TargetNextMetal(INVALID_ENT_REFERENCE);
}

/**
 * Phase: 5 - Board the train
 * Summary: Get on the train before it departs.
 * Entity: prop_dynamic, logic_relay
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The departure relay fires.
 */
static void ZPOAthenaeumV31_BoardTrain()
{
	s_CurrentPhase = ZPOAthenaeumV31_Phase_Train;

	const int trainHammerID = 9234454;
	int train = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_dynamic", trainHammerID);

	if (train == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_athenaeum_v31: Failed to find trainbody prop_dynamic! Hammer ID: %i", trainHammerID);
		return;
	}

	int departure = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_relay", "LR1");

	if (departure == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_athenaeum_v31: Failed to find LR1 logic_relay!");
		return;
	}

	HookSingleEntityOutput(departure, "OnTrigger", ZPOAthenaeumV31_RideTrain, true);

	ZPOAthenaeumV31_ChatMsgSurvivors("The guard is at the station! Get on the train!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(train);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 6 - Ride the train
 * Summary: Stay on the train until it reaches the boat.
 * Entity: path_track
 * Bot action: none (the Phase 5 MOVE_TO_ENTITY stays active)
 * Confirmation: The train stops at the boat.
 */
static void ZPOAthenaeumV31_RideTrain(const char[] output, int caller, int activator, float delay)
{
	int stop = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "Tr14");

	if (stop == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_athenaeum_v31: Failed to find Tr14 path_track!");
		return;
	}

	HookSingleEntityOutput(stop, "OnPass", ZPOAthenaeumV31_RestorePower, true);

	ZPOAthenaeumV31_ChatMsgSurvivors("The train is leaving!");
}

/**
 * Phase: 7 - Restore the power
 * Summary: Press the power switch until the power is restored.
 * Entity: func_button, math_counter
 * Bot action: USE_BUTTON
 * Confirmation: The power counter reaches its maximum.
 */
static void ZPOAthenaeumV31_RestorePower(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "yulockme");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_athenaeum_v31: Failed to find yulockme func_button!");
		return;
	}

	int power = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "mathpower");

	if (power == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_athenaeum_v31: Failed to find mathpower math_counter!");
		return;
	}

	HookSingleEntityOutput(power, "OnHitMax", ZPOAthenaeumV31_ReboardTrain, true);

	ZPOAthenaeumV31_ChatMsgSurvivors("Restore the power!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 8 - Back on the train
 * Summary: Get back on the train before it departs.
 * Entity: math_counter
 * Bot action: MOVETO
 * Confirmation: The train reaches the end trigger and the survivors win.
 */
static void ZPOAthenaeumV31_ReboardTrain(const char[] output, int caller, int activator, float delay)
{
	ZPOAthenaeumV31_ChatMsgSurvivors("Power restored! Get back on the train!");

	float goal[3] = { 3599.3, 8802.3, 47.9 };
	CanAllBotsReachGoal(goal);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
}
