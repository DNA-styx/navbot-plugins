/**
 * zpo_nests_v5.sp
 *
 * NavBot ZPS objective support module for the zpo_nests_v5 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.9.3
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
#define ZPONESTSV5_RANDOM_REMOVE_TIME 5.0

// Map nest number for each entry.
static const int s_NestNumbers[ZPONESTSV5_NEST_COUNT] = { 1, 2, 3, 6, 8, 9, 10, 7, 11 };

// Survivor label of each nest's main info_beacon.
static const char s_NestLabels[ZPONESTSV5_NEST_COUNT][] = {
	"Close Zombiespawn(balcony)", "Close spawn(2nd floor)", "Close Zombiespawn(3rd floor)", "Close spawn(Basement)",
	"Close spawn(3rd floor)", "Close spawn(2nd floor)", "Close Spawn!(4th floor)", "Raise water(3rd floor)", "Close spawn!(1st floor)"
};

// Entity removed when each nest is closed (or removed at random by the map).
// Hold nests: work trigger. Nest 7: water wheel button. Nest 11: area trigger.
static const char s_NestClassnames[ZPONESTSV5_NEST_COUNT][] = {
	"trigger_multiple", "trigger_multiple", "trigger_multiple", "trigger_multiple",
	"trigger_multiple", "trigger_multiple", "trigger_multiple", "func_button", "trigger_multiple"
};
static const int s_NestEntityIDs[ZPONESTSV5_NEST_COUNT] = { 159682, 54984, 86965, 139942, 154822, 258483, 265221, 146553, 365086 };

// Standing position inside each nest's capture zone (the wheel for nest 7, the doorway for nest 11).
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

// Where the team holds for nest 7 while the water rises.
static const float s_WheelHoldPoint[3] = { -670.8, 1041.2, 384.0 };

static int s_NestRefs[ZPONESTSV5_NEST_COUNT];
static bool s_bNestOpen[ZPONESTSV5_NEST_COUNT];

static bool s_bWaterRising;

static int s_TargetNest;
static NavBotZPSObjectiveTypes s_CurrentType;
static int s_CurrentEntityRef;

static bool s_bActive;
static float s_fNextUpdate;
static float s_fStartTime;

void ZPONestsV5_Init()
{
	g_ThinkFunc = ZPONestsV5_Think;

	s_bActive = false;
	s_TargetNest = -1;
	s_CurrentType = NAVBOT_ZPS_OBJECTIVE_NONE;
	s_CurrentEntityRef = INVALID_ENT_REFERENCE;
	s_bWaterRising = false;
	s_fNextUpdate = 0.0;

	ZPONestsV5_WaitForStart();
}

void ZPONestsV5_Think()
{
	if (!s_bActive || GetGameTime() < s_fNextUpdate)
	{
		return;
	}

	// Check the nests once a second.
	s_fNextUpdate = GetGameTime() + 1.0;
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

// Picks a random open nest.
static int ZPONestsV5_PickNest()
{
	int open[ZPONESTSV5_NEST_COUNT];
	int count = 0;

	for (int i = 0; i < ZPONESTSV5_NEST_COUNT; i++)
	{
		if (s_bNestOpen[i])
		{
			open[count++] = i;
		}
	}

	if (count == 0)
	{
		return -1;
	}

	return open[GetRandomInt(0, count - 1)];
}

// Sets the objective for the current step of the target nest, only when it changes.
static void ZPONestsV5_SetObjective(NavBotZPSObjectiveTypes type, int entity)
{
	int entityRef = entity == INVALID_ENT_REFERENCE ? INVALID_ENT_REFERENCE : EntIndexToEntRef(entity);

	if (type == s_CurrentType && entityRef == s_CurrentEntityRef)
	{
		return;
	}

	s_CurrentType = type;
	s_CurrentEntityRef = entityRef;

	NavBotZPSModInterface.ResetObjective();

	if (type == NAVBOT_ZPS_OBJECTIVE_MOVETO)
	{
		float goal[3];
		goal = s_NestPoints[s_TargetNest];

		if (s_TargetNest == ZPONESTSV5_WHEEL_NEST)
		{
			goal = s_WheelHoldPoint;
		}

		CanAllBotsReachGoal(goal);
		NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	}
	else if (type == NAVBOT_ZPS_OBJECTIVE_USE_BUTTON)
	{
		NavBotZPSModInterface.SetObjectiveUseButton(entity);
	}
	else if (type == NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY)
	{
		NavBotZPSModInterface.SetObjectiveGenericTargetEntity(entity);
	}

	NavBotZPSModInterface.SetCurrentObjective(type);
}

static void ZPONestsV5_UpdateNests()
{
	bool anyOpen = false;

	for (int i = 0; i < ZPONESTSV5_NEST_COUNT; i++)
	{
		bool open = EntRefToEntIndex(s_NestRefs[i]) != INVALID_ENT_REFERENCE;

		// The map removes some nests at random just after the round starts.
		if (s_bNestOpen[i] && !open && GetGameTime() >= s_fStartTime + ZPONESTSV5_RANDOM_REMOVE_TIME)
		{
			char msg[128];
			Format(msg, sizeof(msg), "Nest %i closed: %s! Move to the next one!", s_NestNumbers[i], s_NestLabels[i]);
			ZPONestsV5_ChatMsgSurvivors(msg);
		}

		s_bNestOpen[i] = open;
		anyOpen = anyOpen || open;
	}

	if (!anyOpen)
	{
		s_bActive = false;
		NavBotZPSModInterface.ResetObjective();
		return;
	}

	if (s_TargetNest == -1 || !s_bNestOpen[s_TargetNest])
	{
		s_TargetNest = ZPONestsV5_PickNest();
		s_CurrentType = NAVBOT_ZPS_OBJECTIVE_NONE;

		if (s_TargetNest == -1)
		{
			return;
		}

		char msg[128];
		Format(msg, sizeof(msg), "We are heading to Nest %i: %s", s_NestNumbers[s_TargetNest], s_NestLabels[s_TargetNest]);
		ZPONestsV5_ChatMsgSurvivors(msg);
	}

	if (s_TargetNest == ZPONESTSV5_WHEEL_NEST)
	{
		ZPONestsV5_WheelStep();
	}
	else if (s_TargetNest == ZPONESTSV5_POWER_NEST)
	{
		ZPONestsV5_PowerStep();
	}
	else
	{
		ZPONestsV5_SetObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO, INVALID_ENT_REFERENCE);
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
 * Summary: Close a random open nest as a team until every supported nest is closed.
 * Entity: trigger_multiple, func_button, func_breakable, logic_branch
 * Bot action: MOVETO, USE_BUTTON, DESTROY_ENTITY
 * Confirmation: Every supported nest's entity is removed.
 */
static void ZPONestsV5_CloseNests(const char[] output, int caller, int activator, float delay)
{
	for (int i = 0; i < ZPONESTSV5_NEST_COUNT; i++)
	{
		s_NestRefs[i] = INVALID_ENT_REFERENCE;
		s_bNestOpen[i] = false;

		int entity = FindEntityOfHammerID(INVALID_ENT_REFERENCE, s_NestClassnames[i], s_NestEntityIDs[i]);

		// The map removes some nests at random, so a missing nest entity is skipped.
		if (entity == INVALID_ENT_REFERENCE)
		{
			continue;
		}

		s_NestRefs[i] = EntIndexToEntRef(entity);
		s_bNestOpen[i] = true;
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

	s_bActive = true;
	s_fStartTime = GetGameTime();
}

/**
 * Phase: 1a - Nest 7 water wheel
 * Summary: Turn the wheel, then hold nearby while the water rises.
 * Entity: func_button, logic_branch
 * Bot action: USE_BUTTON, then MOVETO
 * Confirmation: The wheel button is removed once the water is fully raised.
 */
static void ZPONestsV5_WheelStep()
{
	if (!s_bWaterRising)
	{
		ZPONestsV5_SetObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON, EntRefToEntIndex(s_NestRefs[ZPONESTSV5_WHEEL_NEST]));
		return;
	}

	ZPONestsV5_SetObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO, INVALID_ENT_REFERENCE);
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

/**
 * Phase: 1b - Nest 11 power and doors
 * Summary: Break the boards, turn on the power, break the door button, then hold the doorway.
 * Entity: func_breakable, func_button, trigger_multiple
 * Bot action: DESTROY_ENTITY, USE_BUTTON, DESTROY_ENTITY, then MOVETO
 * Confirmation: The nest 11 area trigger is removed.
 */
static void ZPONestsV5_PowerStep()
{
	int board = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_breakable", "FB1F");

	if (board != INVALID_ENT_REFERENCE)
	{
		ZPONestsV5_SetObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY, board);
		return;
	}

	int lever = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "zsp11leverBUTTON");

	if (lever != INVALID_ENT_REFERENCE)
	{
		ZPONestsV5_SetObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON, lever);
		return;
	}

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_breakable", "zsp11buttonbreak");

	if (button != INVALID_ENT_REFERENCE)
	{
		ZPONestsV5_SetObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY, button);
		return;
	}

	ZPONestsV5_SetObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO, INVALID_ENT_REFERENCE);
}
