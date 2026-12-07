# Modeled Exterior Ballistics — Provenance

The `muzzle_velocity`, `projectile_mass`, `projectile_diameter` and
`drag_coefficient` fields on `WeaponData` are **MODELED typical-load
approximations for each cartridge class**. They are not measurements of the
incident's firearms or ammunition, and no retrieved source establishes a muzzle
velocity for any specific weapon in this roster.

This mirrors the existing `load_type` / `load_designation` provenance convention:
a modelled figure is labelled as modelled so it is never mistaken for a sourced
one. The values exist so the exterior-ballistics slice models gravity drop and
air drag at realistic magnitudes. They must not be cited as evidence about the
1986 incident. See gap 14 in `docs/KNOWN_FIDELITY_GAPS.md`.

## Values

Muzzle velocities are stored in metres per second. Sources quote feet per second;
the conversion is `fps * 0.3048`.

| Weapon | Class | Muzzle velocity (m/s) | Mass (kg) | Diameter (m) | Cd |
| --- | --- | --- | --- | --- | --- |
| Ruger Mini-14 (.223) | Rifle | 975.0 | 0.0036 | 0.00566 | 0.30 |
| S&W Model 459 (9mm) | Pistol | 370.0 | 0.0080 | 0.00902 | 0.35 |
| .357 Magnum revolvers | Revolver | 427.0 | 0.0102 | 0.00907 | 0.34 |
| .38 Special revolvers | Revolver | 274.0 | 0.0102 | 0.00907 | 0.34 |
| Remington 870 (00 buck) | Shotgun | 405.0 | 0.0035 | 0.00813 | 0.55 |
| S&W Model 3000 (#6 shot) | Shotgun | 400.0 | 0.0013 | 0.00279 | 0.60 |

The shotgun rows model a single representative pellet, not a pattern. Per-pellet
rays and an aggregate wound rule remain deferred.

## Drag model

Quadratic drag, because the Reynolds number of a bullet at 250-1000 m/s is
~1e5-1e6, where drag is dominated by the inertial term and scales with v^2.

Retardation is `k = 0.5 * rho * Cd * A / m` in 1/m, with `rho` = 1.225 kg/m^3 and
`A` the projectile's cross-section. Speed along the launch direction follows
`v(t) = v0 / (1 + k*v0*t)`, and path length is its integral,
`s(t) = ln(1 + k*v0*t) / k`.

## What these values are NOT

- They are not measurements of Platt's, Matix's, or any agent's firearm.
- They do not alter `penetration_power`, `damage_base`, `load_type` or
  `load_designation`, all of which are unchanged.
- Drag scales DELIVERED DAMAGE only. Penetration is not energy-aware; see gap 12.
