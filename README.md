# FixVPhysicsCrush

Counter-Strike: Source, Linux x86_64 only.

A `phys_thruster` pushes the prop it is attached to. While it pushes, vphysics applies impact damage to
whatever the prop hits, players included, so a prop driven into a player crushes it.

## Fix

The plugin hooks `CBaseEntity::AcceptInput` (DHooks) on every `phys_thruster`. After the `Activate` input has
run, it adds `FVPHYSICS_NO_IMPACT_DMG` (0x0400) to the game flags of the attached prop's `IPhysicsObject`,
with `CPhysicsObject::SetGameFlags`.

## Offsets

Checked against the CS:S binaries of build 11345315 (`server_srv.so`, `vphysics_srv.so`), see
`addons/sourcemod/gamedata/FixVPhysicsCrush.games.txt`:

| What | Value (linux64) | How it was checked |
| --- | --- | --- |
| `CPhysicsObject::SetGameFlags` | vtable index 19 | vtable of `CPhysicsObject` rebuilt from the relocations |
| `CPhysicsObject::GetGameFlags` | vtable index 20 | same |
| `CBaseEntity::m_pPhysicsObject` | offset 0x310 | `VPhysicsDestroyObject` reads `0x310(%rdi)` |
| `CBaseEntity::AcceptInput` (sdktools) | vtable index 39 | same as SourceMod's `game.cstrike.txt` |

Windows and 32-bit Linux are not listed: they were not checked, and the plugin stops with an error there.

## Install

Copy `addons/sourcemod/plugins/FixVPhysicsCrush.smx` and `addons/sourcemod/gamedata/FixVPhysicsCrush.games.txt`.
Needs SourceMod 1.13 (64-bit pointers) and DHooks. No config.
