
#pragma newdecls required
#pragma semicolon 1

static bool s_FoundKeys;
static bool s_LabChamberPressed;
static bool s_LabDoorHacked;
static int s_LabDoorTrigger;
static bool s_DeliveringAntiVirus;
static bool s_AntiVirusCarried;
static int s_AntiVirus;
static int s_AntiVirusContainer;

static float ZPOBiotec_GetDetectionRadius()
{
	return g_DetectionRadius * 2.0;
}

static void ZPOBiotec_OnHelipadLockdownPressed(const char[] output, int caller, int activator, float delay)
{
	// The helicopter only lands once survivors hold the helipad and it is clear of zombies.
	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_multiple", "fhh");

	if (trigger == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find the helipad trigger_multiple!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(trigger);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVE_TO_ENTITY);
}

static void ZPOBiotec_OnAntiVirusDelivered()
{
	// The map unlocks the alarm button 3.5 seconds after delivery, bots retry the button until it unlocks.
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "bua");

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find the helipad alarm func_button!");
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOBiotec_OnHelipadLockdownPressed, true);
}

static void ZPOBiotec_SetAntiVirusObjective()
{
	int antivirus = EntRefToEntIndex(s_AntiVirus);
	int container = EntRefToEntIndex(s_AntiVirusContainer);

	if (antivirus == INVALID_ENT_REFERENCE || container == INVALID_ENT_REFERENCE)
	{
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID("anti-virus");

	if (!s_AntiVirusCarried)
	{
		// A drop that misses the container leaves the anti-virus on the floor, pick it up again.
		NavBotZPSModInterface.SetObjectiveDetectionRadius(999999.0);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);
		return;
	}

	NavBotZPSModInterface.SetObjectiveItemUseTarget(container);
	// The anti-virus has no itemid, the target entity lets the carrier recognise it in its inventory.
	NavBotZPSModInterface.SetObjectiveGenericTargetEntity(antivirus);
	NavBotZPSModInterface.SetObjectiveDetectionRadius(80.0);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_DROP_ITEM);
}

static void ZPOBiotec_OnHelicopterArrived(const char[] output, int caller, int activator, float delay)
{
	// The anti-virus container is only enabled once the helicopter arrives.
	// Its receiver trigger is off-center, the anti-virus model in the container marks its middle.
	int container = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "prop_dynamic", "avc");

	if (container == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find the anti-virus container prop_dynamic!");
		return;
	}

	int antivirus = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "anti-virus");

	if (antivirus == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find the anti-virus item_deliver!");
		return;
	}

	s_AntiVirus = EntIndexToEntRef(antivirus);
	s_AntiVirusContainer = EntIndexToEntRef(container);
	s_AntiVirusCarried = GetEntPropEnt(antivirus, Prop_Send, "m_hOwner") != INVALID_ENT_REFERENCE;
	s_DeliveringAntiVirus = true;
	ZPOBiotec_SetAntiVirusObjective();
}

static void ZPOBiotec_OnHelipadDoorOpened(const char[] output, int caller, int activator, float delay)
{
	NavBotZPSModInterface.ResetObjective();

	float helipad[3] = { -2305.0, -1648.0, 256.0 };
	NavBotZPSModInterface.SetObjectiveMoveGoal(helipad);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);

	int track = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "path_track", "t5");

	if (track == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find the helicopter arrival path_track!");
		return;
	}

	HookSingleEntityOutput(track, "OnPass", ZPOBiotec_OnHelicopterArrived, true);
}

static void ZPOBiotec_OnAntiVirusTaken(const char[] output, int caller, int activator, float delay)
{
	NavBotZPSModInterface.ResetObjective();

	// The map unlocks and opens the locked 'dr' doors to the helipad from this same pickup.
	// A MOVETO issued now is computed while they are still shut and fails, so wait for them to fully open.
	const int hammerid = 297302;
	int door = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door_rotating", hammerid);

	if (door == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find the helipad func_door_rotating! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(door, "OnFullyOpen", ZPOBiotec_OnHelipadDoorOpened, true);
}

static void ZPOBiotec_OnAntiVirusKeypadPressed(const char[] output, int caller, int activator, float delay)
{
	int entity = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "item_deliver", "anti-virus");

	if (entity != INVALID_ENT_REFERENCE)
	{
		HookSingleEntityOutput(entity, "OnItemTaken", ZPOBiotec_OnAntiVirusTaken, true);
		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveItemSearchID("anti-virus");
		NavBotZPSModInterface.SetObjectiveDetectionRadius(ZPOBiotec_GetDetectionRadius());
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);
	}
}

static void ZPOBiotec_OnLabArmoryUnlocked(const char[] output, int caller, int activator, float delay)
{
	if (s_LabChamberPressed)
	{
		return;
	}

	// chamber button
	int entity = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "buhl");

	if (entity != INVALID_ENT_REFERENCE)
	{
		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveUseButton(entity);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	}
}

static void ZPOBiotec_OnLabChamberKeypadPressed(const char[] output, int caller, int activator, float delay)
{
	s_LabChamberPressed = true;
	NavBotZPSModInterface.ResetObjective();

	int trigger = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_multiple", "tad");

	if (trigger != INVALID_ENT_REFERENCE)
	{
		s_LabDoorTrigger = EntIndexToEntRef(trigger);
	}
}

static void ZPOBiotec_OnLabKeypadPressed(const char[] output, int caller, int activator, float delay)
{
	// lab security room, optional but contains supplies
	int entity = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_useable", "lbdt2");

	if (entity != INVALID_ENT_REFERENCE)
	{
		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveItemUseTarget(entity);
		NavBotZPSModInterface.SetObjectiveItemSearchID("keys");
		// Since the keys were already found at least once, allow bots to scan the entire map.
		NavBotZPSModInterface.SetObjectiveDetectionRadius(999999.0);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_ITEM);
		HookSingleEntityOutput(entity, "OnUsed", ZPOBiotec_OnLabArmoryUnlocked, true);
	}

	// chamber button
	entity = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "buhl");

	if (entity != INVALID_ENT_REFERENCE)
	{
		HookSingleEntityOutput(entity, "OnPressed", ZPOBiotec_OnLabChamberKeypadPressed, true);
	}
}

static void ZPOBiotec_OnLockdownDisabled(const char[] output, int caller, int activator, float delay)
{
	int entity = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "bul");

	if (entity != INVALID_ENT_REFERENCE)
	{
		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveUseButton(entity);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
		HookSingleEntityOutput(entity, "OnPressed", ZPOBiotec_OnLabKeypadPressed, true);
	}
}

static void ZPOBiotec_OnSecurityRoomKeyboardPressed(const char[] output, int caller, int activator, float delay)
{
	NavBotZPSModInterface.ResetObjective();
	float goal[3];
	// Note: bots won't stay on the trigger, they will defend the room, currently a human is required to complete this objective.
	goal[0] = 1263.0;
	goal[1] = 2400.0;
	goal[2] = 65.0;
	NavBotZPSModInterface.SetObjectiveMoveGoal(goal);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_MOVETO);

	// 'dld' is shared by many doors and OnUser1 fires 45 seconds before they open.
	// Wait for the bottom leaf of the lab door, which opens slowly upwards, to fully open.
	const int hammerid = 776905;
	int entity = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_door", hammerid);

	if (entity == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find the lab lockdown func_door! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(entity, "OnFullyOpen", ZPOBiotec_OnLockdownDisabled, true);
}

static void ZPOBiotec_OnSecurityRoomKeypadPressed(const char[] output, int caller, int activator, float delay)
{
	int button = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_button", "bh");

	if (button == INVALID_ENT_REFERENCE)
	{
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOBiotec_OnSecurityRoomKeyboardPressed, true);
}

static void ZPOBiotec_OnControlRoomKeypadUnlocked(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 98827;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find func_button! Hammer ID: %i", hammerid);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOBiotec_OnSecurityRoomKeypadPressed, true);
}

static void ZPOBiotec_OnPowerSwitchPressed(const char[] output, int caller, int activator, float delay)
{
	// The control room button stays locked for 30 seconds while the computers reboot.
	// The map fires FireUser2 on its keypad model at the same moment it unlocks the button.
	const int hammerid = 98778;
	int keypad = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "prop_dynamic", hammerid);

	if (keypad == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find the control room keypad prop_dynamic! Hammer ID: %i", hammerid);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	HookSingleEntityOutput(keypad, "OnUser2", ZPOBiotec_OnControlRoomKeypadUnlocked, true);
}

static void ZPOBiotec_OnBasementFenceDoorOpen(const char[] output, int caller, int activator, float delay)
{
	const int hammerid = 63483;
	int button = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

	if (button == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find the basement power switch func_button! Hammer ID: %i", hammerid);
		return;
	}

	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveUseButton(button);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
	HookSingleEntityOutput(button, "OnPressed", ZPOBiotec_OnPowerSwitchPressed, true);
}

static void ZPOBiotec_OnBasementDoorOpen(const char[] output, int caller, int activator, float delay)
{
	// hook the door, it's more reliable since the padlock can be unlocked or broken with melee attacks.
	// the door also cannot be closed with +USE
	int fencedoor = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "func_door_rotating", "dp");

	if (fencedoor == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find the basement fence gate door!");
		return;
	}

	const int hammerid = 1515789;
	int padlock = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "trigger_useable", hammerid);

	if (padlock == INVALID_ENT_REFERENCE)
	{
		LogError("zpo_biotec: Failed to find the basement padlock trigger_useable! Hammer ID: %i", hammerid);
		return;
	}

	HookSingleEntityOutput(fencedoor, "OnOpen", ZPOBiotec_OnBasementFenceDoorOpen, true);
	NavBotZPSModInterface.ResetObjective();
	NavBotZPSModInterface.SetObjectiveItemSearchID("keys");
	NavBotZPSModInterface.SetObjectiveItemUseTarget(padlock);
	// Since the keys were already found at least once, allow bots to scan the entire map.
	NavBotZPSModInterface.SetObjectiveDetectionRadius(999999.0);
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_ITEM);
}

static void ZPOBiotec_OnPickupKeys(const char[] output, int caller, int activator, float delay)
{
	if (s_FoundKeys) { return; }

	// basement door
	int target = FindNamedEntityOfClassname(INVALID_ENT_REFERENCE, "trigger_useable", "dbt");

	if (target != INVALID_ENT_REFERENCE)
	{
		HookSingleEntityOutput(target, "OnUsed", ZPOBiotec_OnBasementDoorOpen, true);
		NavBotZPSModInterface.ResetObjective();
		NavBotZPSModInterface.SetObjectiveItemSearchID("keys");
		NavBotZPSModInterface.SetObjectiveItemUseTarget(target);
		NavBotZPSModInterface.SetObjectiveDetectionRadius(999999.0);
		NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_ITEM);
	}
}

static void ZPOBiotec_CheckLabDoorHacked()
{
	if (s_LabChamberPressed && !s_LabDoorHacked)
	{
		int trigger = EntRefToEntIndex(s_LabDoorTrigger);

		if (trigger != INVALID_ENT_REFERENCE)
		{
			bool disabled = GetEntProp(trigger, Prop_Data, "m_bDisabled") != 0;

			if (!disabled)
			{
				LogDebugMessage("Biotec: Lab door trigger enabled, hack completed!");
				s_LabDoorHacked = true;
				s_LabDoorTrigger = INVALID_ENT_REFERENCE;

				NavBotZPSModInterface.ResetObjective();

				const int hammerid = 380672;
				int keypad = FindEntityOfHammerID(INVALID_ENT_REFERENCE, "func_button", hammerid);

				if (keypad != INVALID_ENT_REFERENCE)
				{
					NavBotZPSModInterface.SetObjectiveUseButton(keypad);
					NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_USE_BUTTON);
					HookSingleEntityOutput(keypad, "OnPressed", ZPOBiotec_OnAntiVirusKeypadPressed, true);
				}
			}
		}
	}
}

static void ZPOBiotec_CheckAntiVirusDelivery()
{
	if (!s_DeliveringAntiVirus)
	{
		return;
	}

	int antivirus = EntRefToEntIndex(s_AntiVirus);

	// The map removes the anti-virus once it is delivered.
	if (antivirus == INVALID_ENT_REFERENCE)
	{
		s_DeliveringAntiVirus = false;
		ZPOBiotec_OnAntiVirusDelivered();
		return;
	}

	bool carried = GetEntPropEnt(antivirus, Prop_Send, "m_hOwner") != INVALID_ENT_REFERENCE;

	if (carried != s_AntiVirusCarried)
	{
		s_AntiVirusCarried = carried;
		ZPOBiotec_SetAntiVirusObjective();
	}
}

void ZPOBiotec_Think()
{
	ZPOBiotec_CheckLabDoorHacked();
	ZPOBiotec_CheckAntiVirusDelivery();
}

void ZPOBiotec_Init()
{
	g_ThinkFunc = ZPOBiotec_Think;
	s_FoundKeys = false;
	s_LabChamberPressed = false;
	s_LabDoorHacked = false;
	s_DeliveringAntiVirus = false;

	NavBotZPSModInterface.SetObjectiveItemSearchID("keys");
	NavBotZPSModInterface.SetObjectiveDetectionRadius(ZPOBiotec_GetDetectionRadius());
	NavBotZPSModInterface.SetCurrentObjective(NAVBOT_ZPS_OBJECTIVE_FIND_ITEM);

	HookNamedOutputOfAllEntities("item_deliver", "OnItemTaken", ZPOBiotec_OnPickupKeys, true);
}