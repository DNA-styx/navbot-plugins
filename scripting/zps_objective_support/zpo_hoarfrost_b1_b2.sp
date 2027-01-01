/**
 * zpo_hoarfrost_b1_b2.sp
 *
 * NavBot ZPS objective support module for the zpo_hoarfrost_b1_b2 map.
 * Intended to be #included by zps_objective_support.sp.
 *
 * Module version: 0.5.9
 * Author: Claude.ai guided by DNA.styx
 *
 * Status:
 *
 * Issues:
 */

// Only Init() and Think() are called from outside this file. Every other
// function is static void.

enum HoarfrostDelivery
{
	HOARFROST_DELIVERY_NONE = 0,
	HOARFROST_DELIVERY_VALVE,
	HOARFROST_DELIVERY_BATTERY
};

enum HoarfrostWood
{
	HOARFROST_WOOD_NONE = 0,
	HOARFROST_WOOD_CARRY,
	HOARFROST_WOOD_FIND,
	HOARFROST_WOOD_TABLE,
	HOARFROST_WOOD_GUARD
};

static bool s_WoodActive;
static HoarfrostWood s_WoodState;
static int s_WoodTarget;
static float s_WoodRetry;
static int s_WoodDrop;
static int s_WoodReceiver;
static int s_Tables[12];
static int s_Boards[6];
static int s_Generators[3];
static bool s_GeneratorPressed[3];
static HoarfrostDelivery s_Delivery;
static int s_DeliveryItem;
static int s_DeliveryTarget;
static bool s_DeliveryCarried;
static float s_DeliveryRetry;
static bool s_ValveHold;
static int s_ValveHoldState;
static int s_ValveButton;

void ZPOHoarfrostB1B2_Init()
{
	g_ThinkFunc = ZPOHoarfrostB1B2_Think;

	s_WoodActive = false;
	s_WoodState = HOARFROST_WOOD_NONE;
	s_WoodTarget = INVALID_ENT_REFERENCE;
	s_WoodRetry = 0.0;
	s_WoodDrop = INVALID_ENT_REFERENCE;
	s_WoodReceiver = INVALID_ENT_REFERENCE;

	for (int i = 0; i < 12; i++)
	{
		s_Tables[i] = INVALID_ENT_REFERENCE;
	}

	for (int i = 0; i < 6; i++)
	{
		s_Boards[i] = INVALID_ENT_REFERENCE;
	}

	for (int i = 0; i < 3; i++)
	{
		s_Generators[i] = INVALID_ENT_REFERENCE;
		s_GeneratorPressed[i] = false;
	}

	s_Delivery = HOARFROST_DELIVERY_NONE;
	s_DeliveryItem = INVALID_ENT_REFERENCE;
	s_DeliveryTarget = INVALID_ENT_REFERENCE;
	s_DeliveryCarried = false;
	s_DeliveryRetry = 0.0;
	s_ValveHold = false;
	s_ValveHoldState = -1;
	s_ValveButton = INVALID_ENT_REFERENCE;

	ZPOHoarfrostB1B2_ReachLibrary();
}

void ZPOHoarfrostB1B2_Think()
{
	ZPOHoarfrostB1B2_CheckWood();
	ZPOHoarfrostB1B2_CheckDelivery();
	ZPOHoarfrostB1B2_CheckValveHold();
}

static void ZPOHoarfrostB1B2_ChatMsgSurvivors(const char[] msg)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientTeam(client) == 2)
		{
			PrintToChat(client, "\x04[NAV]\x01 %s", msg);
		}
	}
}

// Switches the wood objective only when the wanted state or table changes.
static void ZPOHoarfrostB1B2_SetWoodObjective(HoarfrostWood state, int target)
{
	int ref = (target == INVALID_ENT_REFERENCE) ? INVALID_ENT_REFERENCE : EntIndexToEntRef(target);

	// A bot that fails to reach the item it picked ends its search, so the search is sent again now and then.
	if (state == s_WoodState && ref == s_WoodTarget && (state != HOARFROST_WOOD_FIND || GetGameTime() < s_WoodRetry))
	{
		return;
	}

	s_WoodState = state;
	s_WoodTarget = ref;
	s_WoodRetry = GetGameTime() + 10.0;

	NavBotZPSModInterface.ResetObjective();

	switch (state)
	{
		case HOARFROST_WOOD_CARRY:
		{
			// The carrier drops the board in front of the fire, into the drop trigger;
			// the other bots follow the carrier.
			NavBotZPSModInterface.SetObjectiveItemSearchID("scrap_wood");
			NavBotZPSModInterface.SetObjectiveItemUseTarget(target);
			NavBotZPSModInterface.SetObjectiveDetectionRadius(64.0);
			NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DROP_ITEM);
		}
		case HOARFROST_WOOD_FIND:
		{
			NavBotZPSModInterface.SetObjectiveItemSearchID("scrap_wood");
			NavBotZPSModInterface.SetObjectiveDetectionRadius(g_DetectionRadius * 2.0);
			NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);
		}
		case HOARFROST_WOOD_TABLE:
		{
			NavBotZPSModInterface.SetObjectiveGenericTargetEntity(target);
			NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DESTROY_ENTITY);
		}
		default:
		{
			float goal[3] = { 10.8, 1473.3, 136.0 };

			NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
			NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
			CanAllBotsReachGoal(goal);
		}
	}
}

// Carry a held board to the fireplace, else pick up a released board, else
// break the next table, else wait in the library.
static void ZPOHoarfrostB1B2_CheckWood()
{
	if (!s_WoodActive)
	{
		return;
	}

	int drop = EntRefToEntIndex(s_WoodDrop);
	int receiver = EntRefToEntIndex(s_WoodReceiver);

	if (drop == INVALID_ENT_REFERENCE || receiver == INVALID_ENT_REFERENCE)
	{
		return;
	}

	float dropPos[3];
	float receiverPos[3];
	GetEntPropVector(drop, Prop_Data, "m_vecAbsOrigin", dropPos);
	GetEntPropVector(receiver, Prop_Data, "m_vecAbsOrigin", receiverPos);

	bool onFloor = false;

	for (int i = 0; i < 6; i++)
	{
		int board = EntRefToEntIndex(s_Boards[i]);

		if (board == INVALID_ENT_REFERENCE)
		{
			continue;
		}

		int owner = GetEntPropEnt(board, Prop_Send, "m_hOwner");

		// Bots carry their own boards to the fireplace; boards held by humans are left to them.
		if (owner != INVALID_ENT_REFERENCE)
		{
			if (owner >= 1 && owner <= MaxClients && IsClientInGame(owner) && IsFakeClient(owner))
			{
				ZPOHoarfrostB1B2_SetWoodObjective(HOARFROST_WOOD_CARRY, drop);
				return;
			}

			continue;
		}

		float pos[3];
		GetEntPropVector(board, Prop_Data, "m_vecAbsOrigin", pos);

		// Boards wait in a storage room until released into the library;
		// delivered boards are moved to the receiver.
		if (GetVectorDistance(pos, dropPos) >= 1200.0)
		{
			continue;
		}

		// Stored boards are hidden from the item search until they are released,
		// and delivered boards once they reach the receiver.
		bool delivered = GetVectorDistance(pos, receiverPos) <= 200.0;

		if (GetEntProp(board, Prop_Send, "m_bCantEquip") != view_as<int>(delivered))
		{
			SetEntProp(board, Prop_Send, "m_bCantEquip", delivered);
		}

		if (!delivered)
		{
			onFloor = true;
		}
	}

	if (onFloor)
	{
		ZPOHoarfrostB1B2_SetWoodObjective(HOARFROST_WOOD_FIND, INVALID_ENT_REFERENCE);
		return;
	}

	// A table whose partner is already broken releases a board straight away.
	int next = INVALID_ENT_REFERENCE;

	for (int i = 0; i < 12; i++)
	{
		int table = EntRefToEntIndex(s_Tables[i]);

		if (table == INVALID_ENT_REFERENCE)
		{
			continue;
		}

		if (EntRefToEntIndex(s_Tables[i ^ 1]) == INVALID_ENT_REFERENCE)
		{
			next = table;
			break;
		}

		if (next == INVALID_ENT_REFERENCE)
		{
			next = table;
		}
	}

	if (next != INVALID_ENT_REFERENCE)
	{
		ZPOHoarfrostB1B2_SetWoodObjective(HOARFROST_WOOD_TABLE, next);
		return;
	}

	ZPOHoarfrostB1B2_SetWoodObjective(HOARFROST_WOOD_GUARD, INVALID_ENT_REFERENCE);
}

// Sends bots after the delivery item when it is on the floor, and back to
// its delivery spot while someone carries it.
static void ZPOHoarfrostB1B2_SetDeliveryObjective(bool carried)
{
	NavBotZPSModInterface.ResetObjective();

	if (!carried)
	{
		if (s_Delivery == HOARFROST_DELIVERY_VALVE)
		{
			NavBotZPSModInterface.SetObjectiveItemSearchID("valve_item");
		}
		else
		{
			NavBotZPSModInterface.SetObjectiveItemSearchID("battery");
		}

		NavBotZPSModInterface.SetObjectiveDetectionRadius(999999.0);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);

		// A bot that fails to reach the item ends its search, so the search is sent again now and then.
		s_DeliveryRetry = GetGameTime() + 10.0;
		return;
	}

	if (s_Delivery == HOARFROST_DELIVERY_VALVE)
	{
		float goal[3] = { -470.3, 1648.8, -152.0 };

		NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
		CanAllBotsReachGoal(goal);
		return;
	}

	int target = EntRefToEntIndex(s_DeliveryTarget);

	if (target == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the boat battery prop_dynamic!");
		return;
	}

	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(target);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

static void ZPOHoarfrostB1B2_CheckDelivery()
{
	if (s_Delivery == HOARFROST_DELIVERY_NONE)
	{
		return;
	}

	int item = EntRefToEntIndex(s_DeliveryItem);

	// The map removes the item once it is delivered.
	if (item == INVALID_ENT_REFERENCE)
	{
		if (s_Delivery == HOARFROST_DELIVERY_VALVE)
		{
			s_ValveHold = true;
			s_ValveHoldState = -1;
		}
		else
		{
			if (!s_DeliveryCarried)
			{
				ZPOHoarfrostB1B2_SetDeliveryObjective(true);
			}

			ZPOHoarfrostB1B2_ChatMsgSurvivors("The engine is starting, survive!");
		}

		s_Delivery = HOARFROST_DELIVERY_NONE;
		return;
	}

	bool carried = GetEntPropEnt(item, Prop_Send, "m_hOwner") != INVALID_ENT_REFERENCE;

	if (carried != s_DeliveryCarried || (!carried && GetGameTime() >= s_DeliveryRetry))
	{
		s_DeliveryCarried = carried;
		ZPOHoarfrostB1B2_SetDeliveryObjective(carried);
	}
}

// The valve stops turning when every survivor leaves its area and has to be
// turned again; bots turn it whenever it is unlocked, otherwise hold.
static void ZPOHoarfrostB1B2_CheckValveHold()
{
	if (!s_ValveHold)
	{
		return;
	}

	int button = EntRefToEntIndex(s_ValveButton);

	if (button == INVALID_ENT_REFERENCE)
	{
		return;
	}

	int state = GetEntProp(button, Prop_Data, "m_bLocked") ? 0 : 1;

	if (state == s_ValveHoldState)
	{
		return;
	}

	s_ValveHoldState = state;

	NavBotZPSModInterface.ResetObjective();

	if (state == 1)
	{
		NavBotZPSModInterface.SetObjectiveUseButton(button);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
		return;
	}

	float goal[3] = { -470.3, 1648.8, -152.0 };

	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	CanAllBotsReachGoal(goal);
}

/**
 * Phase: 0 - Reach the library
 * Summary: Reach the library entrance.
 * Entity: trigger_once
 * Bot action: MOVETO
 * Confirmation: A survivor touches the library entrance trigger.
 */
static void ZPOHoarfrostB1B2_ReachLibrary()
{
	ZPOHoarfrostB1B2_ChatMsgSurvivors("Get to the library before we freeze!");

	const int hammerid = 150948;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", hammerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the library entrance trigger_once! Hammer ID: %i", hammerid);
		return;
	}

	float goal[3] = { 8.0, 464.0, 125.9 };

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	CanAllBotsReachGoal(goal);

	HookSingleEntityOutput(trigger, "OnStartTouch", ZPOHoarfrostB1B2_CollectWood, true);
}

/**
 * Phase: 1 - Collect wood
 * Summary: Break the tables and take the scrap wood to the fireplace.
 * Entity: prop_physics, item_deliver, trigger_deliverydrop, func_breakable
 * Bot action: DESTROY_ENTITY, FIND_ITEM, DROP_ITEM, MOVETO
 * Confirmation: The snow walls break once the last fireplace is lit.
 */
static void ZPOHoarfrostB1B2_CollectWood(const char[] output, int caller, int activator, float delay)
{
	ZPOHoarfrostB1B2_ChatMsgSurvivors("Break the tables and take the scrap wood to the fireplace!");

	const int dropHammerid = 126284;
	int drop = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_deliverydrop", dropHammerid);

	if (drop == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the fireplace trigger_deliverydrop! Hammer ID: %i", dropHammerid);
		return;
	}

	const int receiverHammerid = 126085;
	int receiver = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_itemreceiver", receiverHammerid);

	if (receiver == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the wood trigger_itemreceiver! Hammer ID: %i", receiverHammerid);
		return;
	}

	const int wallHammerid = 132718;
	int wall = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_breakable", wallHammerid);

	if (wall == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the snow wall func_breakable! Hammer ID: %i", wallHammerid);
		return;
	}

	// Table pairs nearest the library centre first. Tables already broken are not found.
	int tables[12] = { 112967, 112975, 112633, 112430, 113716, 113708, 112814, 112822, 113987, 113979, 115130, 115138 };

	for (int i = 0; i < 12; i++)
	{
		int table = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_physics", tables[i]);
		s_Tables[i] = (table == INVALID_ENT_REFERENCE) ? INVALID_ENT_REFERENCE : EntIndexToEntRef(table);
	}

	int board = INVALID_ENT_REFERENCE;
	int count = 0;

	float dropPos[3];
	GetEntPropVector(drop, Prop_Data, "m_vecAbsOrigin", dropPos);

	while ((board = FindNamedEntityOfClassname(board, "item_deliver", "scrap_wood")) != INVALID_ENT_REFERENCE && count < 6)
	{
		s_Boards[count] = EntIndexToEntRef(board);
		count++;

		float pos[3];
		GetEntPropVector(board, Prop_Data, "m_vecAbsOrigin", pos);

		// Stored boards are out of reach; bots would try to path to them.
		if (GetVectorDistance(pos, dropPos) >= 1200.0)
		{
			SetEntProp(board, Prop_Send, "m_bCantEquip", 1);
		}
	}

	if (count == 0)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the scrap wood item_deliver entities!");
	}

	s_WoodDrop = EntIndexToEntRef(drop);
	s_WoodReceiver = EntIndexToEntRef(receiver);
	s_WoodState = HOARFROST_WOOD_NONE;
	s_WoodTarget = INVALID_ENT_REFERENCE;
	s_WoodActive = true;
	ZPOHoarfrostB1B2_CheckWood();

	HookSingleEntityOutput(wall, "OnBreak", ZPOHoarfrostB1B2_FindBasement, true);
}

/**
 * Phase: 2 - Find the basement
 * Summary: Reach the basement.
 * Entity: trigger_once, prop_dynamic
 * Bot action: MOVE_TO_ENTITY
 * Confirmation: A survivor touches the basement entrance trigger.
 */
static void ZPOHoarfrostB1B2_FindBasement(const char[] output, int caller, int activator, float delay)
{
	s_WoodActive = false;

	ZPOHoarfrostB1B2_ChatMsgSurvivors("The fire is lit, let's find the basement!");

	const int hammerid = 235908;
	int trigger = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_once", hammerid);

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the basement entrance trigger_once! Hammer ID: %i", hammerid);
		return;
	}

	// Basement ceiling light.
	const int lightHammerid = 240848;
	int light = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_dynamic", lightHammerid);

	if (light == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the basement light prop_dynamic! Hammer ID: %i", lightHammerid);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(light);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);

	HookSingleEntityOutput(trigger, "OnStartTouch", ZPOHoarfrostB1B2_FindValve, true);
}

/**
 * Phase: 3 - Find the valve
 * Summary: Find the valve wheel.
 * Entity: item_deliver
 * Bot action: FIND_ITEM
 * Confirmation: The valve wheel is taken.
 */
static void ZPOHoarfrostB1B2_FindValve(const char[] output, int caller, int activator, float delay)
{
	int valve = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "valve_item");

	// No valve left means it was already delivered.
	if (valve == INVALID_ENT_REFERENCE || GetEntPropEnt(valve, Prop_Send, "m_hOwner") != INVALID_ENT_REFERENCE)
	{
		ZPOHoarfrostB1B2_TurnValve("", valve, -1, 0.0);
		return;
	}

	ZPOHoarfrostB1B2_ChatMsgSurvivors("The basement is flooded, find the valve!");

	s_Delivery = HOARFROST_DELIVERY_VALVE;
	s_DeliveryItem = EntIndexToEntRef(valve);
	s_DeliveryTarget = INVALID_ENT_REFERENCE;
	s_DeliveryCarried = false;
	ZPOHoarfrostB1B2_SetDeliveryObjective(false);

	HookSingleEntityOutput(valve, "OnItemTaken", ZPOHoarfrostB1B2_TurnValve, true);
}

/**
 * Phase: 4 - Turn the valve
 * Summary: Take the valve wheel to the valve and hold the area.
 * Entity: item_deliver, func_button, logic_timer
 * Bot action: MOVETO, FIND_ITEM, USE_BUTTON
 * Confirmation: The valve timer elapses.
 */
static void ZPOHoarfrostB1B2_TurnValve(const char[] output, int caller, int activator, float delay)
{
	ZPOHoarfrostB1B2_ChatMsgSurvivors("Valve found! Take it to the wheel and hold the area!");

	int timer = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_timer", "valve_timer");

	if (timer == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the valve logic_timer!");
		return;
	}

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "valve_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the valve func_button!");
		return;
	}

	HookSingleEntityOutput(timer, "OnTimer", ZPOHoarfrostB1B2_OpenGeneratorDoors, true);

	s_ValveButton = EntIndexToEntRef(button);
	s_ValveHoldState = -1;

	// The valve is already delivered; hold its area.
	if (caller == INVALID_ENT_REFERENCE)
	{
		s_Delivery = HOARFROST_DELIVERY_NONE;
		s_ValveHold = true;
		return;
	}

	s_Delivery = HOARFROST_DELIVERY_VALVE;
	s_DeliveryItem = EntIndexToEntRef(caller);
	s_DeliveryTarget = INVALID_ENT_REFERENCE;
	s_DeliveryCarried = true;

	float goal[3] = { -470.3, 1648.8, -152.0 };

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);
	CanAllBotsReachGoal(goal);
}

/**
 * Phase: 5 - Open the generator doors
 * Summary: Press the button that opens the generator room doors.
 * Entity: func_button
 * Bot action: USE_BUTTON
 * Confirmation: The button is pressed.
 */
static void ZPOHoarfrostB1B2_OpenGeneratorDoors(const char[] output, int caller, int activator, float delay)
{
	s_Delivery = HOARFROST_DELIVERY_NONE;
	s_ValveHold = false;

	ZPOHoarfrostB1B2_ChatMsgSurvivors("The water is draining, open the generator doors!");

	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "flood_button");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the generator door func_button!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);

	HookSingleEntityOutput(button, "OnPressed", ZPOHoarfrostB1B2_StartGenerators, true);
}

/**
 * Phase: 6 - Start the generators
 * Summary: Press the three generator buttons, last to first.
 * Entity: func_button, math_counter, func_door
 * Bot action: USE_BUTTON
 * Confirmation: The battery closet door is fully open.
 */
static void ZPOHoarfrostB1B2_StartGenerators(const char[] output, int caller, int activator, float delay)
{
	char name[32];
	int first = INVALID_ENT_REFERENCE;

	for (int i = 0; i < 3; i++)
	{
		FormatEx(name, sizeof(name), "gen_button_%i", 3 - i);
		int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", name);

		if (button == INVALID_ENT_REFERENCE)
		{
			LogError("zpo_hoarfrost_b1_b2: Failed to find the generator func_button! Name: %s", name);
			continue;
		}

		s_Generators[i] = EntIndexToEntRef(button);
		HookSingleEntityOutput(button, "OnPressed", ZPOHoarfrostB1B2_OnGeneratorPressed, true);

		if (first == INVALID_ENT_REFERENCE)
		{
			first = button;
		}
	}

	if (first != INVALID_ENT_REFERENCE)
	{
		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveUseButton(first);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	}

	int counter = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "math_counter", "gen_math");

	if (counter == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the generator math_counter!");
	}
	else
	{
		HookSingleEntityOutput(counter, "OnHitMax", ZPOHoarfrostB1B2_OnGeneratorsStarted, true);
	}

	// The closet door opens upwards when the power comes back.
	const int hammerid = 416853;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", hammerid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the battery closet func_door! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(door, "OnFullyOpen", ZPOHoarfrostB1B2_FindBattery, true);
}

static void ZPOHoarfrostB1B2_OnGeneratorPressed(const char[] output, int caller, int activator, float delay)
{
	for (int i = 0; i < 3; i++)
	{
		if (EntRefToEntIndex(s_Generators[i]) == caller)
		{
			s_GeneratorPressed[i] = true;
		}
	}

	for (int i = 0; i < 3; i++)
	{
		int button = EntRefToEntIndex(s_Generators[i]);

		if (!s_GeneratorPressed[i] && button != INVALID_ENT_REFERENCE)
		{
			NavBotZPSModInterface.ResetObjective();
			NavBotZPSModInterface.SetObjectiveUseButton(button);
			NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
			break;
		}
	}
}

static void ZPOHoarfrostB1B2_OnGeneratorsStarted(const char[] output, int caller, int activator, float delay)
{
	ZPOHoarfrostB1B2_ChatMsgSurvivors("The generators are running, power is coming back!");

	// Nothing to press until the battery closet opens.
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_NONE);
	NavBotZPSModInterface.ResetObjective();
}

/**
 * Phase: 7 - Find the battery
 * Summary: Find the battery.
 * Entity: item_deliver
 * Bot action: FIND_ITEM
 * Confirmation: The battery is taken.
 */
static void ZPOHoarfrostB1B2_FindBattery(const char[] output, int caller, int activator, float delay)
{
	ZPOHoarfrostB1B2_ChatMsgSurvivors("Power is on, find the battery upstairs!");

	int battery = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "battery");

	if (battery == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the battery item_deliver!");
		return;
	}

	int boat = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "prop_dynamic", "battery_dyn_boat");

	s_Delivery = HOARFROST_DELIVERY_BATTERY;
	s_DeliveryItem = EntIndexToEntRef(battery);
	s_DeliveryTarget = (boat == INVALID_ENT_REFERENCE) ? INVALID_ENT_REFERENCE : EntIndexToEntRef(boat);
	s_DeliveryCarried = false;
	ZPOHoarfrostB1B2_SetDeliveryObjective(false);

	HookSingleEntityOutput(battery, "OnItemTaken", ZPOHoarfrostB1B2_DeliverBattery, true);
}

/**
 * Phase: 8 - Deliver the battery
 * Summary: Take the battery to the boat and hold while the engine starts.
 * Entity: item_deliver, prop_dynamic, logic_timer
 * Bot action: MOVE_TO_ENTITY, FIND_ITEM
 * Confirmation: The engine timer elapses.
 */
static void ZPOHoarfrostB1B2_DeliverBattery(const char[] output, int caller, int activator, float delay)
{
	ZPOHoarfrostB1B2_ChatMsgSurvivors("Battery found! Take it to the boat!");

	int boat = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "prop_dynamic", "battery_dyn_boat");

	if (boat == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the boat battery prop_dynamic!");
		return;
	}

	int timer = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "logic_timer", "battery_timer");

	if (timer == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the engine logic_timer!");
		return;
	}

	s_Delivery = HOARFROST_DELIVERY_BATTERY;
	s_DeliveryItem = EntIndexToEntRef(caller);
	s_DeliveryTarget = EntIndexToEntRef(boat);
	s_DeliveryCarried = true;

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(boat);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);

	HookSingleEntityOutput(timer, "OnTimer", ZPOHoarfrostB1B2_PullLever, true);
}

/**
 * Phase: 9 - Pull the lever
 * Summary: Pull the boat lever.
 * Entity: func_rot_button
 * Bot action: USE_BUTTON
 * Confirmation: The round ends.
 */
static void ZPOHoarfrostB1B2_PullLever(const char[] output, int caller, int activator, float delay)
{
	s_Delivery = HOARFROST_DELIVERY_NONE;

	ZPOHoarfrostB1B2_ChatMsgSurvivors("The engine is running, pull the lever!");

	int lever = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_rot_button", "boat_lever");

	if (lever == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_hoarfrost_b1_b2: Failed to find the boat func_rot_button!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(lever);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
}
