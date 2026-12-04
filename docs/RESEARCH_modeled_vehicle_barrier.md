# Modeled Vehicle Barrier

Live shot resolution opts a collider into penetration only when it declares both
`barrier_density` and `barrier_material` metadata. Vehicle factory collision
bodies use density `18.0` and the label `modeled sheet-metal/glass vehicle shell
composite`. The value is a gameplay approximation, not a sourced measurement of
sheet metal, glass, or a specific vehicle.

At density `18.0`, the .357's penetration power `55` leaves `37` modeled units,
and its `70` base damage resolves to `47.091`. The .223 Mini-14's power `85`
leaves `67` units and resolves `90` base damage to `70.941`. These are the
resolver's modeled outputs, not empirical ballistic predictions.

This one density applies to the vehicle's entire collision body. A shot that
defeats it excludes that body from subsequent ray casts and continues toward
the occupant; the resolver does not identify which panel or material the ray
crossed. Other geometry has no barrier metadata and remains opaque by default.
