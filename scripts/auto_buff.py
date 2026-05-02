"""Auto-buff script - maintains buffs on your character.

Configure the buff_skills list with skill IDs you want to keep active.
The script checks every 10 seconds if any buffs have expired and recasts them.
"""

# List of buff skill IDs to maintain
# Modify this list for your character's buffs
BUFF_SKILLS = [
    # 1204,  # Wind Walk
    # 1068,  # Might
    # 1040,  # Shield
    # 1036,  # Magic Barrier
    # 1035,  # Mental Shield
    # 1033,  # Resist Poison
    # 1259,  # Resist Shock
    # 1243,  # Bless Shield
]

REBUFF_INTERVAL = 10000  # Check every 10 seconds


async def main():
    Print("Auto-Buff script started!")
    Print(f"Monitoring {len(BUFF_SKILLS)} buff skills")

    while Script.Running:
        for skill_id in BUFF_SKILLS:
            # Check if buff is active
            if not Me.has_buff(skill_id):
                skill = World.get_skill_by_id(skill_id)
                if skill and skill.ready:
                    Print(f"Casting buff: {skill.name} (ID: {skill_id})")
                    await Bot.use_skill(skill_id=skill_id)
                    await Delay(2500)  # Wait for cast

        await Delay(REBUFF_INTERVAL)

    Print("Auto-Buff script stopped.")
