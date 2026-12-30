#include <sourcemod>
#include <sdkhooks>
#include <sdktools>
#include <navbot>

#pragma newdecls required
#pragma semicolon 1

public Plugin myinfo =
{
	name = "ZPS NavBot Objective Support Module",
	author = "caxanga334",
	description = "Adds supports for objective maps.",
	version = "1.0.6",
	url = "https://github.com/caxanga334/navbot-plugins"
};

Function g_ThinkFunc = null; // Think function, called every 1 second
Function g_OnRoundEndFunc = null; // Round end function, called when the round end game event is fired.
ConVar cvar_detradius = null;
ConVar cvar_debug = null;
float g_DetectionRadius;

#include "zps_objective_support/debugcmds.sp"
#include "zps_objective_support/utils.sp"
#include "zps_objective_support/zpo_biotec.sp"
#include "zps_objective_support/zpo_tanker.sp"
#include "zps_objective_support/zpo_corpsington.sp"
#include "zps_objective_support/zpo_keretti.sp"
#include "zps_objective_support/zpo_harvest.sp"
#include "zps_objective_support/zpo_murksville.sp"
#include "zps_objective_support/zpo_zomboeing.sp"
#include "zps_objective_support/zpo_terminal_vf1.sp"
#include "zps_objective_support/zpo_gasdump_nf1.sp"
#include "zps_objective_support/zpo_area41_v7f.sp"
#include "zps_objective_support/zpo_dayofthedead_v3.sp"
#include "zps_objective_support/zpo_abandoned_base_r2.sp"
#include "zps_objective_support/zpo_blackbird_v4.sp"
#include "zps_objective_support/zpo_snowblind_v2.sp"
#include "zps_objective_support/zpo_snowbound_dc_v3.sp"
#include "zps_objective_support/zpo_noexit_h2.sp"
#include "zps_objective_support/zpo_hoarfrost_b1_b2.sp"
#include "zps_objective_support/zpo_shreddingfield.sp"
#include "zps_objective_support/zpo_residentevil_mov_zb_dc6.sp"
#include "zps_objective_support/zpo_ancient_h1.sp"
#include "zps_objective_support/zpo_tommipanic_zb_v12.sp"
#include "zps_objective_support/zpo_subway.sp"
#include "zps_objective_support/zpo_silent_skies_remastered_v5.sp"
#include "zps_objective_support/zpo_facility_a9.sp"
#include "zps_objective_support/zpo_aquatica.sp"
#include "zps_objective_support/zpo_nests_v5.sp"
#include "zps_objective_support/zpo_darkcult_v28.sp"
#include "zps_objective_support/zpo_spacestation_b7.sp"
#include "zps_objective_support/zpo_deadandbreakfast_r4a.sp"
#include "zps_objective_support/zpo_athenaeum_v31.sp"
#include "zps_objective_support/zpo_spacedead_b4.sp"
#include "zps_objective_support/zpo_quarentena_dc_v3.sp"
#include "zps_objective_support/zpo_trainescape_v5b_fix.sp"
#include "zps_objective_support/zpo_dread_hollow_f2.sp"
#include "zps_objective_support/zpo_kingsburg_v41.sp"
#include "zps_objective_support/common.sp"

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	char gamefolder[16];
	GetGameFolderName(gamefolder, sizeof(gamefolder));

	if (strcmp(gamefolder, "zps") == 0)
	{
		return APLRes_Success;
	}

	strcopy(error, err_max, "This plugin is for Zombie Panic! Source only!");
	return APLRes_SilentFailure;
}

public void OnPluginStart()
{
	cvar_detradius = CreateConVar("sm_navbot_zpo_support_detection_radius", "512.0", "Base detection radius for search objectives.");
	cvar_detradius.AddChangeHook(OnDetectionRadiusConvarChanged);
	cvar_debug = CreateConVar("sm_navbot_zpo_support_debug", "0", "If enabled, log debug messages.");

	HookEvent("endslate", Event_RoundEnd, EventHookMode_PostNoCopy);

	AutoExecConfig();

	RegisterDebugCommands();
}

void OnDetectionRadiusConvarChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	g_DetectionRadius = convar.FloatValue;

	// Enforce sane values
	if (g_DetectionRadius < 256.0)
	{
		g_DetectionRadius = 256.0;
	}
}

public void OnConfigsExecuted()
{
	g_DetectionRadius = cvar_detradius.FloatValue;

	if (g_DetectionRadius < 256.0)
	{
		g_DetectionRadius = 256.0;
	}

	DetectObjectiveMap();
	NavBotZPSModInterface.ResetObjective();
	CreateTimer(1.0, Timer_CallThink, .flags = TIMER_FLAG_NO_MAPCHANGE | TIMER_REPEAT);
}

public void OnMapEnd()
{
	// The think function timer is reset before the 
	g_ThinkFunc = null;
	g_OnRoundEndFunc = null;
}

public void OnNavBotModRoundRestart()
{
	RequestFrame(Frame_Init);
}

void Event_RoundEnd(Event event, const char[] name, bool dontBroadcast)
{
	g_ThinkFunc = null;
	NavBotZPSModInterface.ResetObjective();

	if (g_OnRoundEndFunc != null)
	{
		Call_StartFunction(null, g_OnRoundEndFunc);
		Call_Finish();
	}
}

void Timer_CallThink(Handle timer)
{
	if (g_ThinkFunc != null)
	{
		Call_StartFunction(null, g_ThinkFunc);
		Call_Finish();
	}
}