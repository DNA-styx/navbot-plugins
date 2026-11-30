/**
 * zpo_nests_v5.sp
 *
 * NavBot ZPS objective support module for the zpo_nests_v5 map.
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

#define ZPONESTSV5_NEST_COUNT 9
#define ZPONESTSV5_WHEEL_NEST 7
#define ZPONESTSV5_POWER_NEST 8
#define ZPONESTSV5_UPDATE_INTERVAL 1.0
#define ZPONESTSV5_HOLD_WAIT 5.0
#define ZPONESTSV5_RANDOM_REMOVE_TIME 5.0

// Hold nests 1, 2, 3, 6, 8, 9, 10: work trigger_multiple hammer IDs.
// Nest 7: water wheel func_button hammer ID (removed once the water is fully raised).
// Nest 11: area trigger_multiple hammer ID (removed once the nest is closed).
static const int s_NestTriggerIDs[ZPONESTSV5_NEST_COUNT] = { 159682, 54984, 86965, 139942, 154822, 258483, 265221, 146553, 365086 };
// Map nest number for each entry.
static const int s_NestNumbers[ZPONESTSV5_NEST_COUNT] = { 1, 2, 3, 6, 8, 9, 10, 7, 11 };

// Survivor label of each nest's main info_beacon.
static const char s_NestLabels[ZPONESTSV5_NEST_COUNT][] = {
	"Close Zombiespawn(balcony)", "Close spawn(2nd floor)", "Close Zombiespawn(3rd floor)", "Close spawn(Basement)",
	"Close spawn(3rd floor)", "Close spawn(2nd floor)", "Close Spawn!(4th floor)", "Raise water(3rd floor)", "Close spawn!(1st floor)"
};

static const char s_NestClassnames[ZPONESTSV5_NEST_COUNT][] = {
	"trigger_multiple", "trigger_multiple", "trigger_multiple", "trigger_multiple",
	"trigger_multiple", "trigger_multiple", "trigger_multiple", "func_button", "trigger_multiple"
};

// Hold point per nest: a standing position inside each nest's capture zone,
// or the wheel beacon for nest 7.
static const float s_NestPoints[ZPONESTSV5_NEST_COUNT][3] = {
	{ -609.6, -488.1, 400.0 },
	{ 402.6, -366.0, 256.0 },
	{ -1234.1, -258.4, 401.0 },
	{ -1179.5, 872.4, -16.0 },
	{ -1852.5, 1269.6, 384.0 },
	{ -3005.0, 811.2, 256.0 },
	{ -1233.5, -161.5, 544.0 },
	{ -664.0, 910.0, 331.0 },
	{ -646.5, -61.1, 112.0 }
};

// Hold radius per nest. Capture zones are small, so bots must stand close to the hold point.
static const float s_NestHoldRadius[ZPONESTSV5_NEST_COUNT] = { 24.0, 24.0, 24.0, 24.0, 24.0, 24.0, 24.0, 96.0, 24.0 };

// Nest 11 parts: power lever, door button breakable, doorway hold zone.
static const float s_PowerLeverPoint[3] = { -1047.0, -23.7, 109.5 };
static const float s_DoorButtonPoint[3] = { -754.5, -395.0, 99.0 };
static int s_PowerLeverRef;
static int s_DoorButtonRef;

static int s_NestTriggerRefs[ZPONESTSV5_NEST_COUNT];
static bool s_bNestOpen[ZPONESTSV5_NEST_COUNT];
static bool s_bNestClosed[ZPONESTSV5_NEST_COUNT];
static bool s_bStatusCmdAdded;
static int s_TargetNest;
static int s_BoardRef;
static ConVar s_cvFirstNest;
static bool s_bWaterRising;
static bool s_bHolding;
static float s_fNextUpdate;
static float s_fStartTime;

void ZPONestsV5_Init()
{
	g_ThinkFunc = ZPONestsV5_Think;

	if (!s_bStatusCmdAdded)
	{
		RegAdminCmd("sm_navbot_zpo_nests_status", ZPONestsV5_StatusCmd, ADMFLAG_GENERIC, "Lists the zpo_nests_v5 nests that are active, closed or removed by the map.");
		s_bStatusCmdAdded = true;
	}

	if (s_cvFirstNest == null)
	{
		s_cvFirstNest = CreateConVar("sm_navbot_zpo_nests_first", "0", "Test only: map nest number the team goes to first on zpo_nests_v5. 0 = nearest nest.");
	}
	s_TargetNest = -1;
	s_BoardRef = INVALID_ENT_REFERENCE;
	s_bWaterRising = false;
	s_bHolding = false;
	s_fNextUpdate = 0.0;

	ZPONestsV5_WaitForStart();
}

void ZPONestsV5_Think()
{
	if (!s_bHolding || GetGameTime() < s_fNextUpdate)
	{
		return;
	}

	s_fNextUpdate = GetGameTime() + ZPONESTSV5_UPDATE_INTERVAL;
	ZPONestsV5_UpdateNests();
}

static void ZPONestsV5_ChatMsgSurvivors(const char[] msg)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}
}

static NavBot ZPONestsV5_GetSurvivorBot(int client)
{
	if (!IsClientInGame(client) || !NavBotManager.IsNavBot(client))
	{
		return NULL_NAVBOT;
	}

	if (GetClientTeam(client) != 2 || !IsPlayerAlive(client))
	{
		return NULL_NAVBOT;
	}

	return NavBotManager.GetNavBotByIndex(client);
}

// Returns true if the given survivor bot can build a path to the nest's hold point.
static bool ZPONestsV5_CanReachNest(NavBot bot, int nest)
{
	float goal[3];
	goal = s_NestPoints[nest];

	MeshNavigator nav = new MeshNavigator();
	bool reachable = nav.ComputeToPos(bot, goal, 0.0, false);
	delete nav;

	return reachable;
}

static void ZPONestsV5_StopSurvivorCommands()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		NavBot bot = ZPONestsV5_GetSurvivorBot(client);

		if (bot != NULL_NAVBOT)
		{
			bot.SendPluginCommand(NAVBOT_PLUGINCMD_STOPCMD);
		}
	}
}

// Picks the open nest nearest to the average position of the survivor bots,
// skipping nests the first survivor bot cannot path to.
static int ZPONestsV5_PickNest()
{
	float centre[3];
	int bots = 0;
	NavBot pathBot = NULL_NAVBOT;

	for (int client = 1; client <= MaxClients; client++)
	{
		NavBot bot = ZPONestsV5_GetSurvivorBot(client);

		if (bot == NULL_NAVBOT)
		{
			continue;
		}

		if (pathBot == NULL_NAVBOT)
		{
			pathBot = bot;
		}

		float pos[3];
		GetClientAbsOrigin(client, pos);
		AddVectors(centre, pos, centre);
		bots++;
	}

	if (bots == 0)
	{
		return -1;
	}

	ScaleVector(centre, 1.0 / float(bots));

	int first = s_cvFirstNest.IntValue;

	for (int i = 0; i < ZPONESTSV5_NEST_COUNT && first > 0; i++)
	{
		if (s_NestNumbers[i] == first && s_bNestOpen[i] && ZPONestsV5_CanReachNest(pathBot, i))
		{
			return i;
		}
	}

	int best = -1;
	float bestDist = 0.0;

	for (int i = 0; i < ZPONESTSV5_NEST_COUNT; i++)
	{
		if (!s_bNestOpen[i] || !ZPONestsV5_CanReachNest(pathBot, i))
		{
			continue;
		}

		float dist = GetVectorDistance(centre, s_NestPoints[i]);

		if (best == -1 || dist < bestDist)
		{
			best = i;
			bestDist = dist;
		}
	}

	return best;
}

static void ZPONestsV5_UpdateNests()
{
	bool anyOpen = false;

	for (int i = 0; i < ZPONESTSV5_NEST_COUNT; i++)
	{
		bool open = EntRefToEntIndex(s_NestTriggerRefs[i]) != INVALID_ENT_REFERENCE;

		// The map removes some nests at random just after the round starts.
		if (s_bNestOpen[i] && !open && GetGameTime() >= s_fStartTime + ZPONESTSV5_RANDOM_REMOVE_TIME)
		{
			s_bNestClosed[i] = true;
			ZPONestsV5_ChatMsgSurvivors("Nest closed, move to the next one!");
		}

		s_bNestOpen[i] = open;
		anyOpen = anyOpen || open;
	}

	bool retarget = s_TargetNest != -1 && !s_bNestOpen[s_TargetNest];

	if (!anyOpen)
	{
		s_bHolding = false;
	}

	for (int client = 1; client <= MaxClients; client++)
	{
		NavBot bot = ZPONestsV5_GetSurvivorBot(client);

		if (bot == NULL_NAVBOT)
		{
			continue;
		}

		if (retarget || !anyOpen)
		{
			bot.SendPluginCommand(NAVBOT_PLUGINCMD_STOPCMD);
		}
	}

	if (!anyOpen)
	{
		return;
	}

	if (s_TargetNest != -1 && !retarget)
	{
		for (int client = 1; client <= MaxClients; client++)
		{
			NavBot bot = ZPONestsV5_GetSurvivorBot(client);

			if (bot == NULL_NAVBOT)
			{
				continue;
			}

			if (!ZPONestsV5_CanReachNest(bot, s_TargetNest))
			{
				retarget = true;
			}

			break;
		}
	}

	if (s_TargetNest == -1 || retarget)
	{
		s_TargetNest = ZPONestsV5_PickNest();

		if (s_TargetNest == -1)
		{
			return;
		}

		char msg[128];
		Format(msg, sizeof(msg), "We are heading to Nest %i: %s", s_NestNumbers[s_TargetNest], s_NestLabels[s_TargetNest]);
		ZPONestsV5_ChatMsgSurvivors(msg);
	}

	// The FB1F boards on the way to nest 11 are broken first with the DESTROY_ENTITY objective.
	if (s_TargetNest == ZPONESTSV5_POWER_NEST)
	{
		int board = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_breakable", "FB1F");

		if (board != INVALID_ENT_REFERENCE)
		{
			if (EntRefToEntIndex(s_BoardRef) != board)
			{
				if (s_BoardRef == INVALID_ENT_REFERENCE)
				{
					ZPONestsV5_StopSurvivorCommands();
				}

				s_BoardRef = EntIndexToEntRef(board);

				NavBotZPSModInterface.ResetObjective();
				NavBotZPSModInterface.SetObjectiveGenericTargetEntity(board);
				NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
			}

			return;
		}
	}

	if (s_BoardRef != INVALID_ENT_REFERENCE)
	{
		s_BoardRef = INVALID_ENT_REFERENCE;
		NavBotZPSModInterface.ResetObjective();
	}

	float goal[3];
	goal = s_NestPoints[s_TargetNest];

	// Entity one bot presses, or entity every bot attacks, for the current nest step.
	int useEntity = INVALID_ENT_REFERENCE;
	int destroyEntity = INVALID_ENT_REFERENCE;

	if (s_TargetNest == ZPONESTSV5_WHEEL_NEST && !s_bWaterRising)
	{
		useEntity = EntRefToEntIndex(s_NestTriggerRefs[ZPONESTSV5_WHEEL_NEST]);
	}
	else if (s_TargetNest == ZPONESTSV5_POWER_NEST)
	{
		// Nest 11 order: power lever, then door button, then hold the doorway.
		useEntity = EntRefToEntIndex(s_PowerLeverRef);

		if (useEntity != INVALID_ENT_REFERENCE)
		{
			goal = s_PowerLeverPoint;
		}
		else
		{
			destroyEntity = EntRefToEntIndex(s_DoorButtonRef);

			if (destroyEntity != INVALID_ENT_REFERENCE)
			{
				goal = s_DoorButtonPoint;
			}
		}
	}

	// Only the bot nearest a button presses it; several bots at one button block each other.
	int useClient = 0;

	if (useEntity != INVALID_ENT_REFERENCE)
	{
		float bestDist = 0.0;

		for (int client = 1; client <= MaxClients; client++)
		{
			if (ZPONestsV5_GetSurvivorBot(client) == NULL_NAVBOT)
			{
				continue;
			}

			float pos[3];
			GetClientAbsOrigin(client, pos);
			float dist = GetVectorDistance(pos, goal);

			if (useClient == 0 || dist < bestDist)
			{
				useClient = client;
				bestDist = dist;
			}
		}
	}

	for (int client = 1; client <= MaxClients; client++)
	{
		NavBot bot = ZPONestsV5_GetSurvivorBot(client);

		if (bot == NULL_NAVBOT)
		{
			continue;
		}

		if (NavBotBehaviorInterface.IsRunningPluginCommand(bot.GetBehaviorInterface()))
		{
			continue;
		}

		if (useEntity != INVALID_ENT_REFERENCE)
		{
			if (client == useClient)
			{
				bot.SendPluginCommand(NAVBOT_PLUGINCMD_USE_ENTITY, useEntity);
			}

			continue;
		}

		if (destroyEntity != INVALID_ENT_REFERENCE)
		{
			bot.SendPluginCommand(NAVBOT_PLUGINCMD_SEEK_AND_DESTROY, destroyEntity);
			continue;
		}

		float pos[3];
		GetClientAbsOrigin(client, pos);

		if (GetVectorDistance(pos, goal) <= s_NestHoldRadius[s_TargetNest])
		{
			bot.SendPluginCommand(NAVBOT_PLUGINCMD_WAIT, ZPONESTSV5_HOLD_WAIT);
		}
		else
		{
			bot.SendPluginCommand(NAVBOT_PLUGINCMD_MOVE_TO, goal);
		}
	}
}

/**
 * Phase: 0 - Wait for start
 * Summary: Wait for survivors to leave the spawn area.
 * Entity: trigger_once
 * Bot action: none
 * Confirmation: The start trigger fires.
 */
static void ZPONestsV5_WaitForStart()
{
	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_once", "StTr");

	// The start trigger is removed once it fires, so a missing trigger means the round has started.
	if (trigger == INVALID_ENT_REFERENCE)
	{
		ZPONestsV5_CloseNests("", INVALID_ENT_REFERENCE, INVALID_ENT_REFERENCE, 0.0);
		return;
	}

	HookSingleEntityOutput(trigger, "OnTrigger", ZPONestsV5_CloseNests, true);
}

/**
 * Phase: 1 - Close nests
 * Summary: Close the nearest nest as a team until every supported nest is closed.
 * Entity: trigger_multiple, func_button, func_breakable, logic_branch
 * Bot action: per-bot MOVE_TO, WAIT, USE_ENTITY and SEEK_AND_DESTROY plugin commands
 * Confirmation: Every hold nest's work trigger is removed.
 */
static void ZPONestsV5_CloseNests(const char[] output, int caller, int activator, float delay)
{
	for (int i = 0; i < ZPONESTSV5_NEST_COUNT; i++)
	{
		s_NestTriggerRefs[i] = INVALID_ENT_REFERENCE;
		s_bNestOpen[i] = false;
		s_bNestClosed[i] = false;

		int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, s_NestClassnames[i], s_NestTriggerIDs[i]);

		// The map removes some nests at random, so a missing work trigger is skipped.
		if (trigger == INVALID_ENT_REFERENCE)
		{
			continue;
		}

		s_NestTriggerRefs[i] = EntIndexToEntRef(trigger);
		s_bNestOpen[i] = true;
	}

	// The map removes some nests at random, so missing Nest 11 parts are skipped.
	s_PowerLeverRef = INVALID_ENT_REFERENCE;
	s_DoorButtonRef = INVALID_ENT_REFERENCE;

	int entity = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", 340786);

	if (entity != INVALID_ENT_REFERENCE)
	{
		s_PowerLeverRef = EntIndexToEntRef(entity);
	}

	entity = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", 346306);

	if (entity != INVALID_ENT_REFERENCE)
	{
		s_DoorButtonRef = EntIndexToEntRef(entity);
	}

	int branch = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_branch", "zsp7branch");

	if (branch == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_nests_v5: Failed to find logic_branch! Name: zsp7branch");
	}
	else
	{
		HookSingleEntityOutput(branch, "OnFalse", ZPONestsV5_OnWaterRising, true);
	}

	ZPONestsV5_ChatMsgSurvivors("Close the zombie nests! Stick together and hold each one!");

	NavBotZPSModInterface.ResetObjective();

	s_TargetNest = -1;
	s_bHolding = true;
	s_fNextUpdate = 0.0;
	s_fStartTime = GetGameTime();
}

// The wheel branch is false while the water rises and true once a zombie reverses it.
static void ZPONestsV5_OnWaterRising(const char[] output, int caller, int activator, float delay)
{
	s_bWaterRising = true;
	HookSingleEntityOutput(caller, "OnTrue", ZPONestsV5_OnWaterDraining, true);
}

static void ZPONestsV5_OnWaterDraining(const char[] output, int caller, int activator, float delay)
{
	s_bWaterRising = false;
	HookSingleEntityOutput(caller, "OnFalse", ZPONestsV5_OnWaterRising, true);
}

static Action ZPONestsV5_StatusCmd(int client, int args)
{
	if (!s_bHolding && s_TargetNest == -1)
	{
		ReplyToCommand(client, "zpo_nests_v5: nests not started yet.");
		return Plugin_Handled;
	}

	for (int i = 0; i < ZPONESTSV5_NEST_COUNT; i++)
	{
		char state[32];

		if (s_bNestOpen[i])
		{
			strcopy(state, sizeof(state), "active");
		}
		else if (s_bNestClosed[i])
		{
			strcopy(state, sizeof(state), "closed");
		}
		else
		{
			strcopy(state, sizeof(state), "removed by map");
		}

		ReplyToCommand(client, "zpo_nests_v5: nest %i %s - %s%s", s_NestNumbers[i], s_NestLabels[i], state, i == s_TargetNest ? " (team target)" : "");
	}

	return Plugin_Handled;
}
