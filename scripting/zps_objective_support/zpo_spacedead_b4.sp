/**
 * zpo_spacedead_b4.sp
 *
 * NavBot ZPS objective support module for the zpo_spacedead_b4 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.3.0
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

static int s_RoundSerial;

void ZPOSpacedeadB4_Init()
{
	g_ThinkFunc = ZPOSpacedeadB4_Think;

	s_RoundSerial++;

	ZPOSpacedeadB4_Start();
}

void ZPOSpacedeadB4_Think()
{
}

static void ZPOSpacedeadB4_ChatMsgSurvivors(const char[] msg)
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
 * Phase: 0 - Start
 * Summary: Leave the tram.
 * Entity: trigger_once
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor touches the start trigger.
 */
static void ZPOSpacedeadB4_Start()
{
	const int hammerid = 527138;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", hammerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the start trigger_once! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(trigger, "OnTrigger", ZPOSpacedeadB4_FindBattery, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 1 - Battery
 * Summary: Find the robot's battery.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The battery button is pressed.
 */
static void ZPOSpacedeadB4_FindBattery(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 397619;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the battery func_button! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOSpacedeadB4_GoToRobot, true);

	ZPOSpacedeadB4_ChatMsgSurvivors("Find the robot's battery!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 2 - Robot
 * Summary: Go to the robot.
 * Entity: prop_physics
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: The robot's activation button arrives at the robot.
 */
static void ZPOSpacedeadB4_GoToRobot(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 397729;
	int battery = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_physics", hammerid);

	if (battery == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the robot battery prop_physics! Hammer ID: %i", hammerid);
		return;
	}

	CreateTimer(6.0, ZPOSpacedeadB4_ActivateRobot, s_RoundSerial, TIMER_FLAG_NO_MAPCHANGE);

	ZPOSpacedeadB4_ChatMsgSurvivors("Battery found, take it to the robot!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(battery);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 3 - Laser
 * Summary: Activate the robot's laser.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The activation button is pressed.
 */
static Action ZPOSpacedeadB4_ActivateRobot(Handle timer, any serial)
{
	if (serial != s_RoundSerial)
	{
		return Plugin_Stop;
	}

	const int hammerid = 397805;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the robot activation func_button! Hammer ID: %i", hammerid);
		return Plugin_Stop;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOSpacedeadB4_WaitForCut, true);

	ZPOSpacedeadB4_ChatMsgSurvivors("Activate the robot's laser!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);

	return Plugin_Stop;
}

/**
 * Phase: 4 - Cutting
 * Summary: Wait for the laser to cut through.
 * Entity: path_track
 * Bot action: none (roam)
 * Confirmation: The laser target reaches the end of its path.
 */
static void ZPOSpacedeadB4_WaitForCut(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 288245;
	int track = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "path_track", hammerid);

	if (track == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the laser path_track! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(track, "OnPass", ZPOSpacedeadB4_EnterDeck, true);

	ZPOSpacedeadB4_ChatMsgSurvivors("Laser cutting, keep clear of the beam!");

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 5 - Deck
 * Summary: Enter the observation deck.
 * Entity: trigger_once
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor touches the observation deck trigger.
 */
static void ZPOSpacedeadB4_EnterDeck(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 169599;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", hammerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the observation deck trigger_once! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(trigger, "OnTrigger", ZPOSpacedeadB4_WaitForShip, true);

	ZPOSpacedeadB4_ChatMsgSurvivors("Enter the observation deck!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 6 - Ship
 * Summary: Wait for the ship to arrive.
 * Entity: logic_case
 * Bot action: none (roam)
 * Confirmation: The com button is placed on the deck.
 */
static void ZPOSpacedeadB4_WaitForShip(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 400098;
	int picker = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "logic_case", hammerid);

	if (picker == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the com button logic_case! Hammer ID: %i", hammerid);
		return;
	}

	char caseOutput[16];

	for (int i = 1; i <= 8; i++)
	{
		FormatEx(caseOutput, sizeof(caseOutput), "OnCase%02d", i);
		HookSingleEntityOutput(picker, caseOutput, ZPOSpacedeadB4_ContactShip, true);
	}

	ZPOSpacedeadB4_ChatMsgSurvivors("Wait for a ship to arrive!");

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 7 - Contact
 * Summary: Contact the ship.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The com button is pressed.
 */
static void ZPOSpacedeadB4_ContactShip(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 399864;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the com func_button! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOSpacedeadB4_CallBridge, true);

	ZPOSpacedeadB4_ChatMsgSurvivors("Contact the ship!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 8 - Bridge
 * Summary: Bring the sliding bridge over.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The near barrier finishes opening.
 */
static void ZPOSpacedeadB4_CallBridge(const char[] output, int caller, int activator, float delay)
{
	const int buttonHammerID = 209448;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonHammerID);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the bridge call func_button! Hammer ID: %i", buttonHammerID);
		return;
	}

	const int barrierHammerID = 220953;
	int barrier = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", barrierHammerID);

	if (barrier == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the near bridge barrier func_door! Hammer ID: %i", barrierHammerID);
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOSpacedeadB4_ButtonPressed, true);
	HookSingleEntityOutput(barrier, "OnFullyOpen", ZPOSpacedeadB4_CrossBridge, true);

	ZPOSpacedeadB4_ChatMsgSurvivors("Ship contacted! Bring the bridge over!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

// Clears a button objective once its single-use button is pressed.
static void ZPOSpacedeadB4_ButtonPressed(const char[] output, int caller, int activator, float delay)
{
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 9 - Crossing
 * Summary: Board the bridge and send it across.
 * Entity: func_button, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The far barrier finishes opening.
 */
static void ZPOSpacedeadB4_CrossBridge(const char[] output, int caller, int activator, float delay)
{
	const int buttonHammerID = 209512;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonHammerID);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the bridge send func_button! Hammer ID: %i", buttonHammerID);
		return;
	}

	const int barrierHammerID = 221060;
	int barrier = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", barrierHammerID);

	if (barrier == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the far bridge barrier func_door! Hammer ID: %i", barrierHammerID);
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOSpacedeadB4_ButtonPressed, true);
	HookSingleEntityOutput(barrier, "OnFullyOpen", ZPOSpacedeadB4_HangarEntrance, true);

	ZPOSpacedeadB4_ChatMsgSurvivors("Get on the bridge and send it across!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 10 - Hangar entrance
 * Summary: Press the hangar entrance button.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The hangar entrance button is pressed.
 */
static void ZPOSpacedeadB4_HangarEntrance(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 509269;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the hangar entrance func_button! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOSpacedeadB4_ReachHangar, true);

	ZPOSpacedeadB4_ChatMsgSurvivors("Open the hangar entrance!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 11 - Hangar
 * Summary: Reach the hangar.
 * Entity: trigger_once
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor touches the hangar trigger.
 */
static void ZPOSpacedeadB4_ReachHangar(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 478656;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", hammerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the hangar trigger_once! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(trigger, "OnTrigger", ZPOSpacedeadB4_OpenHangarDoors, true);

	ZPOSpacedeadB4_ChatMsgSurvivors("Get to the hangar!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 12 - Hangar doors
 * Summary: Open the hangar doors.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The hangar door button is pressed.
 */
static void ZPOSpacedeadB4_OpenHangarDoors(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 436112;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the hangar door func_button! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOSpacedeadB4_WaitForDropship, true);

	ZPOSpacedeadB4_ChatMsgSurvivors("Open the hangar doors!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 13 - Dropship
 * Summary: Wait for the dropship to land.
 * Entity: path_track
 * Bot action: none (roam)
 * Confirmation: The dropship reaches its landing point.
 */
static void ZPOSpacedeadB4_WaitForDropship(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 262038;
	int track = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "path_track", hammerid);

	if (track == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the dropship landing path_track! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(track, "OnPass", ZPOSpacedeadB4_BoardDropship, true);

	ZPOSpacedeadB4_ChatMsgSurvivors("Wait for the dropship to land!");

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 14 - Escape
 * Summary: Board the dropship.
 * Entity: trigger_once
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor touches the dropship trigger and the round ends.
 */
static void ZPOSpacedeadB4_BoardDropship(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 473697;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", hammerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_spacedead_b4: Failed to find the dropship trigger_once! Hammer ID: %i", hammerid);
		return;
	}

	ZPOSpacedeadB4_ChatMsgSurvivors("Get on the dropship!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}
