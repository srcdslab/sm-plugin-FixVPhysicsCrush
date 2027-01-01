#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <dhooks>

/*
 * phys_thruster pushes the prop it is attached to (m_attachedObject). While a prop is
 * pushed, vphysics applies impact damage to what it hits, players included: a prop
 * pushed into a player crushes it.
 *
 * FVPHYSICS_NO_IMPACT_DMG (game/shared/physics_shared.h) tells vphysics not to do that
 * damage for one physics object. The plugin sets it on the IPhysicsObject of the prop
 * once the thruster has been activated.
 *
 * Fix: AcceptInput is hooked on phys_thruster. After "Activate" has run, the flag is
 * added to the attached object with CPhysicsObject::SetGameFlags.
 */

#define FVPHYSICS_NO_IMPACT_DMG 0x0400

public Plugin myinfo =
{
	name = "FixVPhysicsCrush",
	author = "BotoX",
	description = "Stops props pushed by a phys_thruster from crushing players (no vphysics impact damage)",
	version = "1.0.0",
	url = "https://github.com/srcdslab/sm-plugin-FixVPhysicsCrush"
};

Handle g_hAcceptInput;
Handle g_hSetGameFlags;
Handle g_hGetGameFlags;
int g_iPhysicsObjectOffset;

public void OnPluginStart()
{
	Handle hGameData = LoadGameConfigFile("FixVPhysicsCrush.games");
	if (!hGameData)
		SetFailState("Couldn't load FixVPhysicsCrush gamedata.");

	// CPhysicsObject::SetGameFlags(unsigned short)
	StartPrepSDKCall(SDKCall_Raw);
	if (!PrepSDKCall_SetFromConf(hGameData, SDKConf_Virtual, "CPhysicsObject::SetGameFlags"))
	{
		delete hGameData;
		SetFailState("Failed to find CPhysicsObject::SetGameFlags in FixVPhysicsCrush gamedata.");
	}
	PrepSDKCall_AddParameter(SDKType_PlainOldData, SDKPass_Plain);
	g_hSetGameFlags = EndPrepSDKCall();

	// CPhysicsObject::GetGameFlags() const, returns unsigned short
	StartPrepSDKCall(SDKCall_Raw);
	if (!PrepSDKCall_SetFromConf(hGameData, SDKConf_Virtual, "CPhysicsObject::GetGameFlags"))
	{
		delete hGameData;
		SetFailState("Failed to find CPhysicsObject::GetGameFlags in FixVPhysicsCrush gamedata.");
	}
	PrepSDKCall_SetReturnInfo(SDKType_PlainOldData, SDKPass_Plain);
	g_hGetGameFlags = EndPrepSDKCall();

	g_iPhysicsObjectOffset = GameConfGetOffset(hGameData, "CBaseEntity::m_pPhysicsObject");
	delete hGameData;

	if (!g_hSetGameFlags || !g_hGetGameFlags)
		SetFailState("Failed to create the CPhysicsObject game flags calls.");
	if (g_iPhysicsObjectOffset == -1)
		SetFailState("Missing CBaseEntity::m_pPhysicsObject in FixVPhysicsCrush gamedata.");

	// CBaseEntity::AcceptInput(const char *, CBaseEntity *, CBaseEntity *, variant_t, int)
	// Only the input name (parameter 1) is declared: the plugin never reads the variant_t or
	// outputID, so their size does not matter and is not guessed here.
	hGameData = LoadGameConfigFile("sdktools.games");
	if (!hGameData)
		SetFailState("Couldn't load sdktools gamedata.");

	int iAcceptInputOffset = GameConfGetOffset(hGameData, "AcceptInput");
	delete hGameData;
	if (iAcceptInputOffset == -1)
		SetFailState("Failed to find AcceptInput offset.");

	g_hAcceptInput = DHookCreate(iAcceptInputOffset, HookType_Entity, ReturnType_Bool, ThisPointer_CBaseEntity, OnAcceptInput);
	if (!g_hAcceptInput)
		SetFailState("Failed to DHook AcceptInput.");

	DHookAddParam(g_hAcceptInput, HookParamType_CharPtr);

	// Late load: phys_thruster entities that already exist.
	// FindEntityByClassname returns an entity reference (index | serial << 16, negative once the
	// serial is high), not an index: convert it before hooking (seen on MAPS TEST, 01/01/2027).
	int entity = INVALID_ENT_REFERENCE;
	while ((entity = FindEntityByClassname(entity, "phys_thruster")) != INVALID_ENT_REFERENCE)
	{
		int index = EntRefToEntIndex(entity);
		if (index == INVALID_ENT_REFERENCE && IsValidEntity(entity))
			index = entity;
		if (index != INVALID_ENT_REFERENCE)
			OnEntityCreated(index, "phys_thruster");
	}
}

public void OnEntityCreated(int entity, const char[] classname)
{
	if (StrEqual(classname, "phys_thruster"))
	{
		// Post hook: the original Activate has already run when the flag is set, so the
		// attached object is resolved whichever way the thruster finds it.
		DHookEntity(g_hAcceptInput, true, entity);
	}
}

public MRESReturn OnAcceptInput(int entity, Handle hReturn, Handle hParams)
{
	if (!IsValidEntity(entity))
		return MRES_Ignored;

	char sCommand[128];
	DHookGetParamString(hParams, 1, sCommand, sizeof(sCommand));

	if (!StrEqual(sCommand, "Activate", false))
		return MRES_Ignored;

	int attachedObject = GetEntPropEnt(entity, Prop_Data, "m_attachedObject");
	if (attachedObject == INVALID_ENT_REFERENCE || !IsValidEntity(attachedObject))
		return MRES_Ignored;

	Address vphysObj = GetVPhysicsObject(attachedObject);
	if (vphysObj == Address_Null)
		return MRES_Ignored;

	int flags = VPhysicsGetGameFlags(vphysObj);
	VPhysicsSetGameFlags(vphysObj, flags | FVPHYSICS_NO_IMPACT_DMG);

	return MRES_Ignored;
}

// GetGameFlags returns an unsigned short in AX. The upper half of EAX/RAX is not defined,
// so mask it before using it.
int VPhysicsGetGameFlags(Address vphysicsObj)
{
	return SDKCall(g_hGetGameFlags, vphysicsObj) & 0xFFFF;
}

void VPhysicsSetGameFlags(Address vphysicsObj, int flags)
{
	SDKCall(g_hSetGameFlags, vphysicsObj, flags & 0xFFFF);
}

// Reads the full 64-bit IPhysicsObject* (CBaseEntity::m_pPhysicsObject, server_srv.so).
Address GetVPhysicsObject(int entity)
{
	return LoadAddressFromAddress(GetEntityAddress(entity) + view_as<Address>(g_iPhysicsObjectOffset));
}
