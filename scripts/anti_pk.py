"""Anti-PK script - detects nearby players and takes defensive action.

When a player comes within detection range, the bot can:
1. Send an alert
2. Move to a safe location
3. Use defensive skills
4. Log out
"""

DETECT_RANGE = 1500  # Player detection range
SAFE_X, SAFE_Y, SAFE_Z = 0, 0, 0  # Set safe location coordinates
ACTION = "retreat"  # "retreat", "logout", or "alert"
WHITELIST = []  # Player names to ignore (party members, friends)


async def main():
    Print("Anti-PK script started!")
    Print(f"Detection range: {DETECT_RANGE}")
    Print(f"Action on detect: {ACTION}")

    while Script.Running:
        # Check for nearby players
        for char in CharList:
            if char.name in WHITELIST:
                continue

            dist = Me.dist_to(obj=char)
            if dist <= DETECT_RANGE:
                Print(
                    f"WARNING: Player detected - {char.name}"
                    f" (Lv.{char.level}) at distance {int(dist)}"
                )

                if ACTION == "retreat":
                    if SAFE_X != 0:
                        Print("Retreating to safe location!")
                        await Bot.cancel_target()
                        await Bot.move_to(SAFE_X, SAFE_Y, SAFE_Z)
                    else:
                        Print("No safe location set, using unstuck!")
                        await Bot.unstuck()

                elif ACTION == "logout":
                    Print("Logging out!")
                    await Bot.say("bb", chat_type=0)
                    await Delay(1000)
                    Script.Stop()
                    return

                elif ACTION == "alert":
                    Print(f"ALERT: {char.name} is nearby!")
                    # Could also send notification via webhook, etc.

                await Delay(5000)
                break

        await Delay(2000)

    Print("Anti-PK script stopped.")
