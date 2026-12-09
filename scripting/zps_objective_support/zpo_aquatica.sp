/**
 * zpo_aquatica.sp
 *
 * NavBot ZPS objective support module for the zpo_aquatica map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.4.1
 * Author: Claude.ai guided by DNA.styx
 *
 * Status: Unusable
 *
 * Issues: Survivor bots unable to ride lift
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

// Keycard carrier hunted in Phase 4 (0 when no hunt is active).
static int s_CarrierUserId = 0;
static float s_NextHuntOrder = 0.0;

void ZPOAquatica_Init()
{
	g_ThinkFunc = ZPOAquatica_Think;

	s_CarrierUserId = 0;
	s_NextHuntOrder = 0.0;

	ZPOAquatica_Start();
}

void ZPOAquatica_Think()
{
	if (s_CarrierUserId == 0 || GetGameTime() < s_NextHuntOrder)
	{
		return;
	}

	s_NextHuntOrder = GetGameTime() + 2.0;

	int carrier = GetClientOfUserId(s_CarrierUserId);

	if (carrier == 0 || !IsPlayerAlive(carrier))
	{
		return;
	}

	// Keeps a carrier bot where the map teleported it.
	if (NavBotManager.IsNavBot(carrier))
	{
		NavBot carrierBot = NavBotManager.GetNavBotByIndex(carrier);

		if (carrierBot != NULL_NAVBOT && !NavBotBehaviorInterface.IsRunningPluginCommand(carrierBot.GetBehaviorInterface()))
		{
			carrierBot.SendPluginCommand(NAVBOT_PLUGINCMD_WAIT, 5.0);
		}
	}

	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client) || !IsPlayerAlive(client) || GetClientTeam(client) != 2 || !NavBotManager.IsNavBot(client))
		{
			continue;
		}

		NavBot bot = NavBotManager.GetNavBotByIndex(client);

		if (bot == NULL_NAVBOT || NavBotBehaviorInterface.IsRunningPluginCommand(bot.GetBehaviorInterface()))
		{
			continue;
		}

		bot.SendPluginCommand(NAVBOT_PLUGINCMD_SEEK_AND_DESTROY, carrier);
	}
}

static void ZPOAquatica_ChatMsgSurvivors(const char[] msg)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}

	LogDebugMessage("Aquatica: Phase message: %s", msg);
}

/**
 * Phase: 0 - Start
 * Summary: Wait for the round start trigger.
 * Entity: trigger_once
 * Bot action: none
 * Confirmation: start trigger fires OnTrigger.
 */
static void ZPOAquatica_Start()
{
	const int hammerid = 2906908;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", hammerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find start trigger_once! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(trigger, "OnTrigger", ZPOAquatica_GetInside, true);
}

/**
 * Phase: 1 - Get inside
 * Summary: Get inside the facility.
 * Entity: trigger_once, func_button
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: inside trigger fires OnTrigger.
 */
static void ZPOAquatica_GetInside(const char[] output, int caller, int activator, float delay)
{
	const int triggerHammerID = 900783;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", triggerHammerID);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find inside trigger_once! Hammer ID: %i", triggerHammerID);
		return;
	}

	const int buttonHammerID = 816863;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonHammerID);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find documents func_button! Hammer ID: %i", buttonHammerID);
		return;
	}

	HookSingleEntityOutput(trigger, "OnTrigger", ZPOAquatica_FindDocuments, true);

	ZPOAquatica_ChatMsgSurvivors("Get inside the facility!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 2 - Find documents
 * Summary: Press the documents button.
 * Entity: func_button, filter_activator_team
 * Bot action: USE_BUTTON
 * Confirmation: survivor team filter fires OnPass.
 */
static void ZPOAquatica_FindDocuments(const char[] output, int caller, int activator, float delay)
{
	const int buttonHammerID = 816863;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", buttonHammerID);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find documents func_button! Hammer ID: %i", buttonHammerID);
		return;
	}

	const int filterHammerID = 4846667;
	int filter = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "filter_activator_team", filterHammerID);

	if (filter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find survivor filter_activator_team! Hammer ID: %i", filterHammerID);
		return;
	}

	HookSingleEntityOutput(filter, "OnPass", ZPOAquatica_WaitForKeycard, true);

	ZPOAquatica_ChatMsgSurvivors("Find the documents!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 3 - Wait for keycard
 * Summary: Wait for a zombie to take the keycard.
 * Entity: trigger_once
 * Bot action: none (roam)
 * Confirmation: keycard trigger fires OnTrigger.
 */
static void ZPOAquatica_WaitForKeycard(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 6532924;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", hammerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find keycard trigger_once! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(trigger, "OnTrigger", ZPOAquatica_KillCarrier, true);

	ZPOAquatica_ChatMsgSurvivors("We have the documents! A zombie will grab the keycard - watch out!");

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 4 - Kill carrier
 * Summary: Kill the zombie carrying the keycard.
 * Entity: logic_relay
 * Bot action: SEEK_AND_DESTROY plugin command
 * Confirmation: security relay fires OnTrigger.
 */
static void ZPOAquatica_KillCarrier(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 950492;
	int relay = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "logic_relay", hammerid);

	if (relay == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find security logic_relay! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(relay, "OnTrigger", ZPOAquatica_Security, true);

	if (activator > 0 && activator <= MaxClients && IsClientInGame(activator))
	{
		s_CarrierUserId = GetClientUserId(activator);
		s_NextHuntOrder = 0.0;
	}

	ZPOAquatica_ChatMsgSurvivors("A zombie has the keycard - kill it!");
}

// Targets the first security computer still standing.
static void ZPOAquatica_TargetComputer()
{
	int computer = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_breakable", "DS");

	if (computer == INVALID_ENT_REFERENCE)
	{
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(computer);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
}

static void ZPOAquatica_OnComputerBroken(const char[] output, int caller, int activator, float delay)
{
	ZPOAquatica_TargetComputer();
}

static void ZPOAquatica_OnSecurityDoorOpen(const char[] output, int caller, int activator, float delay)
{
	ZPOAquatica_TargetComputer();
}

/**
 * Phase: 5 - Security
 * Summary: Open the security doors and destroy the two computers.
 * Entity: trigger_multiple, func_door, func_breakable, math_counter
 * Bot action: MOVE_TO_ENTITY, then DESTROY_ENTITY
 * Confirmation: computer counter fires OnHitMax.
 */
static void ZPOAquatica_Security(const char[] output, int caller, int activator, float delay)
{
	s_CarrierUserId = 0;

	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client) || !IsPlayerAlive(client) || GetClientTeam(client) != 2 || !NavBotManager.IsNavBot(client))
		{
			continue;
		}

		NavBot bot = NavBotManager.GetNavBotByIndex(client);

		if (bot != NULL_NAVBOT)
		{
			bot.SendPluginCommand(NAVBOT_PLUGINCMD_STOPCMD);
		}
	}

	const int counterHammerID = 2535665;
	int counter = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "math_counter", counterHammerID);

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find computer math_counter! Hammer ID: %i", counterHammerID);
		return;
	}

	HookSingleEntityOutput(counter, "OnHitMax", ZPOAquatica_Cart, true);

	int computer = INVALID_ENT_REFERENCE;

	while ((computer = FindNamedEntityOfClassname(computer, "func_breakable", "DS")) != INVALID_ENT_REFERENCE)
	{
		HookSingleEntityOutput(computer, "OnBreak", ZPOAquatica_OnComputerBroken, true);
	}

	ZPOAquatica_ChatMsgSurvivors("Keycard zombie is dead! Go to security and destroy the computers!");

	const int doorHammerID = 434262;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", doorHammerID);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find security func_door! Hammer ID: %i", doorHammerID);
		return;
	}

	// Door already open (toggle state TS_AT_TOP).
	if (GetEntProp(door, Prop_Data, "m_toggle_state") == 0)
	{
		ZPOAquatica_TargetComputer();
		return;
	}

	const int triggerHammerID = 556959;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_multiple", triggerHammerID);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find security door trigger_multiple! Hammer ID: %i", triggerHammerID);
		return;
	}

	HookSingleEntityOutput(door, "OnFullyOpen", ZPOAquatica_OnSecurityDoorOpen, true);

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 6 - Cart
 * Summary: Stand in the barrel cart trigger until it reaches the fuse.
 * Entity: trigger_multiple, path_track
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: cart passes the fuse path_track.
 */
static void ZPOAquatica_Cart(const char[] output, int caller, int activator, float delay)
{
	const int triggerHammerID = 1811312;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_multiple", triggerHammerID);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find cart trigger_multiple! Hammer ID: %i", triggerHammerID);
		return;
	}

	const int trackHammerID = 1811228;
	int track = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "path_track", trackHammerID);

	if (track == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find fuse path_track! Hammer ID: %i", trackHammerID);
		return;
	}

	HookSingleEntityOutput(track, "OnPass", ZPOAquatica_Fuse, true);

	ZPOAquatica_ChatMsgSurvivors("Computers destroyed! Push the barrel cart to the fuse!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

/**
 * Phase: 7 - Fuse
 * Summary: Light the fuse.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: fuse button fires OnPressed.
 */
static void ZPOAquatica_Fuse(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 999657;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find fuse func_button! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(button, "OnPressed", ZPOAquatica_WaitForExplosion, true);

	ZPOAquatica_ChatMsgSurvivors("The cart is in place! Light the fuse!");

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}

/**
 * Phase: 8 - Wait for explosion
 * Summary: Wait for the barrels to explode.
 * Entity: logic_relay
 * Bot action: none (roam)
 * Confirmation: explosion relay fires OnTrigger.
 */
static void ZPOAquatica_WaitForExplosion(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 999693;
	int relay = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "logic_relay", hammerid);

	if (relay == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_aquatica: Failed to find explosion logic_relay! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(relay, "OnTrigger", ZPOAquatica_AntiVirus, true);

	ZPOAquatica_ChatMsgSurvivors("Fuse is lit! Get clear of the barrels!");

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 9 - AntiVirus
 * Summary: Get the AntiVirus.
 * Entity: n/a
 * Bot action: none (roam)
 * Confirmation: n/a
 */
static void ZPOAquatica_AntiVirus(const char[] output, int caller, int activator, float delay)
{
	ZPOAquatica_ChatMsgSurvivors("The way is open! Get the AntiVirus!");

	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}
