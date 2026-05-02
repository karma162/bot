"""Patrol route script - moves along predefined waypoints while farming.

Define your route as a list of (x, y, z) coordinates.
The bot will walk between them in a loop, targeting and killing mobs along the way.
"""

# Define your patrol route waypoints
# Replace these with actual coordinates from your server
ROUTE = [
    # (x, y, z),
    # (x2, y2, z2),
    # (x3, y3, z3),
]

MOVE_TIMEOUT = 15000  # Max time to reach a waypoint (ms)
FARM_RANGE = 1500  # Target range while at each point


async def main():
    if not ROUTE:
        Print("No route defined! Edit the ROUTE list with your waypoints.")
        Print("Use /loc command in-game to get coordinates.")
        return

    Print(f"Patrol Route script started with {len(ROUTE)} waypoints")
    route_index = 0

    # Find closest waypoint to start from
    min_dist = float('inf')
    for i, (x, y, z) in enumerate(ROUTE):
        dist = Me.dist_to(x, y, z)
        if dist < min_dist:
            min_dist = dist
            route_index = i
    Print(f"Starting from waypoint #{route_index} (distance: {int(min_dist)})")

    while Script.Running:
        # Move to next waypoint
        x, y, z = ROUTE[route_index]
        Print(f"Moving to waypoint #{route_index}: ({x}, {y}, {z})")

        # Move toward waypoint, farm along the way
        while Me.dist_to(x, y, z) > 100 and Script.Running:
            # Check for nearby mobs
            targeted = await Bot.auto_target(range_val=FARM_RANGE)
            if targeted and Script.Target and not Script.Target.dead:
                # Kill the mob
                while Script.Target and not Script.Target.dead and Script.Running:
                    await Bot.attack(pause_time=1500)
                # Pick up loot
                await Bot.pickup(range_val=300)

            # Continue moving
            await Bot.dmove_to(x, y, z)
            await Delay(2000)

        # Advance to next waypoint
        route_index = (route_index + 1) % len(ROUTE)
        Print(f"Reached waypoint, next: #{route_index}")

    Print("Patrol Route script stopped.")
