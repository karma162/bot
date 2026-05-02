"""Auto-farming script - targets, attacks, and loots nearby mobs.

This script mimics the basic Adrenaline Bot farming behavior:
1. Auto-target nearest attackable NPC
2. Attack with auto-attack
3. Use combat skills when available
4. Pick up loot after kill
5. Use HP/MP potions when needed
6. Return to farming spot if too far

Usage in L2Bot scripting engine:
    Bot, World, Me, Script are automatically available.
"""


async def main():
    Print("Auto-Farm script started!")
    Print(f"Character: {Me.name} (Level {Me.level})")
    Print(f"Position: {Me.x}, {Me.y}, {Me.z}")

    # Save starting position
    spot_x, spot_y, spot_z = Me.x, Me.y, Me.z
    farm_range = 2000
    pickup_range = 300

    while Script.Running:
        # Check if dead
        if Me.dead:
            Print("Character is dead! Waiting for resurrection...")
            await Delay(5000)
            await Bot.go_home()
            await Delay(10000)
            continue

        # Check HP potion
        if Me.hp < 50:
            Print(f"HP low ({Me.hp}%), using potion")
            await Bot.use_item(item_id=1539)  # Greater Healing Potion
            await Delay(1000)

        # Check MP potion
        if Me.mp < 30:
            Print(f"MP low ({Me.mp}%), using potion")
            await Bot.use_item(item_id=728)  # Mana Potion
            await Delay(1000)

        # Pick up nearby drops
        drop_count = await Bot.pickup(range_val=pickup_range)
        if drop_count > 0:
            Print(f"Picked up {drop_count} items")
            continue

        # Find and target nearest mob
        if Script.Target is None or Script.Target.dead:
            targeted = await Bot.auto_target(range_val=farm_range)
            if not targeted:
                # No targets, wait a bit
                await Delay(2000)

                # Return to spot if too far
                dist = Me.dist_to(spot_x, spot_y, spot_z)
                if dist > farm_range:
                    Print(f"Returning to spot (distance: {int(dist)})")
                    await Bot.move_to(spot_x, spot_y, spot_z)
                continue

        # Attack target
        if Script.Target and not Script.Target.dead:
            await Bot.attack(pause_time=1500)

        await Delay(500)

    Print("Auto-Farm script stopped.")
