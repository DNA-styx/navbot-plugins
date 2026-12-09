/**
 * zpo_nests_v5.sp
 *
 * NavBot ZPS objective support module for the zpo_nests_v5 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.11.1
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

#define ZPONESTSV5_NEST_COUNT 9
#define ZPONESTSV5_BOARDS_NEST 4
#define ZPONESTSV5_WHEEL_NEST 7
#define ZPONESTSV5_POWER_NEST 8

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

// Standing position inside each nest's capture zone (the water hold point for nest 7, the doorway for nest 11).
static const float s_NestPoints[ZPONESTSV5_NEST_COUNT][3] = {
	{ -609.6, -488.1, 400.0 },
	{ 402.6, -366.0, 256.0 },
	{ -1234.1, -258.4, 401.0 },
	{ -1179.5, 872.4, -16.0 },
	{ -1852.5, 1269.6, 384.0 },
	{ -3005.0, 811.2, 256.0 },
	{ -1233.5, -161.5, 544.0 },
	{ -670.8, 1041.2, 384.0 },
	{ -646.5, -61.1, 112.0 }
};

// Nest entry removed by each case of the map's random logic_cases (-1 = a nest this module does not handle).
static const char s_CaseNames[][] = { "CASE9insteadof", "zsp10case", "zsp11CASE" };
static const int s_CaseNests[][] = {
	{ 2, 4, 5, -1, -1, -1 },
	{ 1, 6, -1, -1, -1, -1 },
	{ 3, -1, 0, 7, 8, 8 }
};

static int s_NestRefs[ZPONESTSV5_NEST_COUNT];
static bool s_bNestOpen[ZPONESTSV5_NEST_COUNT];
static bool s_bNestRemoved[ZPONESTSV5_NEST_COUNT];
static int s_CasesPending;

static bool s_bWaterRising;

static int s_TargetNest;
static NavBotZPSObjectiveTypes s_CurrentType;
static int s_CurrentEntityRef;

static bool s_bActive;

void ZPONestsV5_Init()
{
	g_ThinkFunc = ZPONestsV5_Think;

	s_bActive = false;
	s_TargetNest = -1;
	s_CurrentType = NAVBOT_ZPS_OBJECTIVE_NONE;
	s_CurrentEntityRef = INVALID_ENT_REFERENCE;
	s_bWaterRising = false;

	ZPONestsV5_WaitForStart();
}

void ZPONestsV5_Think()
{
	if (!s_bActive)
	{
		return;
	}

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

// Sets the target to a random open nest. Only called while at least one nest is open.
static void ZPONestsV5_PickNest()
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

	s_TargetNest = open[GetRandomInt(0, count - 1)];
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
		bool open = !s_bNestRemoved[i] && EntRefToEntIndex(s_NestRefs[i]) != INVALID_ENT_REFERENCE;

		if (s_bNestOpen[i] && !open && !s_bNestRemoved[i])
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

	// Wait until the map has picked which nests to remove.
	if (s_CasesPending > 0)
	{
		return;
	}

	if (s_TargetNest == -1 || !s_bNestOpen[s_TargetNest])
	{
		ZPONestsV5_PickNest();
		s_CurrentType = NAVBOT_ZPS_OBJECTIVE_NONE;

		char msg[128];
		Format(msg, sizeof(msg), "We are heading to Nest %i: %s", s_NestNumbers[s_TargetNest], s_NestLabels[s_TargetNest]);
		ZPONestsV5_ChatMsgSurvivors(msg);
	}

	if (s_TargetNest == ZPONESTSV5_BOARDS_NEST)
	{
		ZPONestsV5_BoardsStep();
	}
	else if (s_TargetNest == ZPONESTSV5_WHEEL_NEST)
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
		s_bNestRemoved[i] = false;

		int entity = FindEntityOfHammerID(INVALID_ENT_REFERENCE, s_NestClassnames[i], s_NestEntityIDs[i]);

		// The map removes some nests at random, so a missing nest entity is skipped.
		if (entity == INVALID_ENT_REFERENCE)
		{
			continue;
		}

		s_NestRefs[i] = EntIndexToEntRef(entity);
		s_bNestOpen[i] = true;
	}

	// The map's logic_cases pick the nests to remove; hook every case output of each.
	// When the start trigger had already fired before this module started (no caller),
	// the cases have already run and the removed nests are already gone.
	s_CasesPending = 0;

	for (int c = 0; c < sizeof(s_CaseNames) && caller != INVALID_ENT_REFERENCE; c++)
	{
		int logicCase = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_case", s_CaseNames[c]);

		if (logicCase == INVALID_ENT_REFERENCE)
		{
			continue;
		}

		s_CasesPending++;

		for (int n = 1; n <= 6; n++)
		{
			char caseOutput[16];
			Format(caseOutput, sizeof(caseOutput), "OnCase%02d", n);
			HookSingleEntityOutput(logicCase, caseOutput, ZPONestsV5_OnNestCase, true);
		}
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
}

// Marks the nest removed by the case the map picked.
static void ZPONestsV5_OnNestCase(const char[] output, int caller, int activator, float delay)
{
	char name[32];
	GetEntPropString(caller, Prop_Data, "m_iName", name, sizeof(name));

	int caseNumber = StringToInt(output[6]);

	for (int c = 0; c < sizeof(s_CaseNames); c++)
	{
		if (strcmp(name, s_CaseNames[c], false) != 0)
		{
			continue;
		}

		if (caseNumber >= 1 && caseNumber <= 6 && s_CaseNests[c][caseNumber - 1] != -1)
		{
			s_bNestRemoved[s_CaseNests[c][caseNumber - 1]] = true;
		}

		s_CasesPending--;
		return;
	}
}

/**
 * Phase: 1a - Nest 8 boards
 * Summary: Break the two boards on the 4th floor doorway, then hold the nest.
 * Entity: func_breakable, trigger_multiple
 * Bot action: DESTROY_ENTITY, then MOVETO
 * Confirmation: The nest 8 work trigger is removed.
 */
static void ZPONestsV5_BoardsStep()
{
	int board = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", 273869);

	if (board == INVALID_ENT_REFERENCE)
	{
		board = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", 273852);
	}

	if (board != INVALID_ENT_REFERENCE)
	{
		ZPONestsV5_SetObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY, board);
		return;
	}

	ZPONestsV5_SetObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO, INVALID_ENT_REFERENCE);
}

/**
 * Phase: 1b - Nest 7 water wheel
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
 * Phase: 1c - Nest 11 power and doors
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
