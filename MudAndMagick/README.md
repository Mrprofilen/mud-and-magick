# Mud and Magick

Mud and Magick turns Mud and Blood into a fantasy dungeon crawler that you play in real time and can pause at any moment. You start alone in a frontier camp with one person and a little money. Hire a party, buy supplies and fight your way down the five floors of Blackroot Cavern to a goblin king, or see how deep you can get in the endless Hollowdeep. Wounds take time to heal, the dead stay dead, and the world remembers what you did in it, even if your whole party dies.

This is version 0.10.1, an alpha for Mud and Blood 1.0b. Testing of the first playable version is still going on.


<a id="run-the-prototype"></a>
## Install and start

1. In QuarterMaster, create a separate profile and enable Theatre, Fantasy Wardrobe and Mud and Magick. If you got a zip file as a tester, drag it onto the QuarterMaster window. It contains all three.
2. Keep the older mods Mud and Magick Icons and Mud and Magick Main Menu off. They are part of this mod now.
3. Start the game. The main menu shows your current world and a button to start or continue. You can also start from **MODS → OPERATIONS → Mud and Magick**.

While the mod is on, Campaign, Classic, Mazocore, Trench, Career and Squad are hidden. Their saves are not changed. Turn the mod off to play them again.

The first time you open a window, the game offers a short tour of it. You can see any tour again with the **Tour** button above the window or under **F1**, **Tours**.

You can change most keys under **F1**, **Keys**. This guide uses the default keys.

If you use QuarterMaster 3.x, open **Mods** > **Browse** and choose **Reinstall** on Mud and Magick to get all three mods again. **Update** only updates Mud and Magick.

## Selecting and moving

- Click someone to select them, or drag a box around several people. Hold **Shift** to add to the selection. The keys **1** to **9** select one person and **Tab** selects everyone. Click empty ground to deselect.
- Right-click the ground to move the selected people, an enemy to attack it, or a wounded friend to treat them. Hold **Shift** to add the order to the ones they already have.
- Press **E** to use what is close: stairs, doors, chests, items, plants and people. A label shows what the key will do. Press **Q** to drop an item.
- Press **Space** to pause. You can give orders while the game is paused.
- Move the camera with WASD or the arrow keys, scroll to zoom, and press **Home** to center it.

People find their own way around walls and water, but only through areas your party has explored. If you send them somewhere unexplored, they go as far as they know the way. Wading through a river is half as fast as walking, so look for the bridge or the ford.

Hold **Alt** and click one of your own people to take a closer look at them. For an enemy, a body or a villager, a normal click is enough.

## Fighting

Your people defend themselves against enemies they can see, even if they are not selected. If you point at an enemy while someone is selected, you see their chance to hit.

- **Hold position (H)** makes the selected people stay where they are. They only attack what they can reach. If nobody is selected, it applies to the whole party. It also cancels queued orders. Press **H** again or order an attack to end it.
- **Leaving a fight:** if someone walks away from an enemy, one enemy gets a free hit on them. Hold **Alt** and right-click to back away slowly without that hit. The same rule applies to enemies who run from you.
- **Surprise:** an attack on an enemy who has not noticed you counts as an attack from behind.
- **Archers** wait for a clear line, but an arrow can hit anyone who gets in its way. They can shoot past a friend directly in front of them. Up close or without arrows, they switch to a melee weapon. Once a fight is really over they collect arrows nearby. They leave an arrow if you last saw an enemy near it, or if someone was shot there by an enemy you could not see. If you send an archer away, they collect only within 120 pixels of the new position until they shoot again or you release Hold position. Some arrows break.
- **Casters** step up behind your fighters. Cone of frost slows enemies up to 200 pixels away. Fireball deals full damage inside the inner circle and half at the outer edge. Lightning bolt interrupts spells along its path.
- The default for friendly fire is **Arrows only**, including Volley. It applies to both sides. Choose **Off** to protect friends from arrows too, or **Everything** to let spells and sweeping attacks hurt them. With **Everything**, Spark and Sacred flame still pass friends within 100 pixels of your caster, but friends farther away can block them.
- After a parry, people sometimes strike back right away. Skill, Dexterity and a light weapon make that more likely.

You can leave a fight by the stairs. Enemies close behind follow you, but never into the frontier camp.

## Orders and formations

Press **O** for the Orders window. There you choose how the selected people behave, which enemy they attack first, when they fall back, and whom they follow or protect. These orders stay active until you change them, also after you travel or load the game.

- **Cease fire (U)** stops people from shooting and casting unless you order it. They still defend themselves in melee.
- **Defensive** makes people wait until the fight has begun. **Ranged** makes them keep their distance. The window explains the other behaviours.
- Right-click a name in the party list to make the selected people follow that person.

Press **L** to line up the selected people in a formation, and **L** again to end it. Without a formation, everyone walks to the spot you click. In formation they move together at the speed of the slowest, with fighters in front, spears behind them, and archers and casters at the back. To choose where they face, keep the right button held and drag. Hold **Ctrl** while you drag to set the distance between them. The Orders window has the shapes and a picture in which you can drag people to other places. For your own shape, place people on the map and choose **Custom**.

## Abilities and magic

The bar above the party list shows the abilities of the selected person. Click one or press its key (**R F T Y Z V B**), then click a target on the map or in the party list. **N** shows more abilities. Before you click, the map shows the range, everyone who will be hit, and friends in danger. Right-click or press **Escape** to cancel.

- Right-click an ability to let that person use it automatically. Its tooltip says when they will.
- **Cone of frost** hits less hard but slows everyone it hits. **Fireball** deals full damage inside the inner circle of its preview and only half at the edge. **Lightning bolt** goes through a whole line of enemies and interrupts anyone who is casting.
- If a caster is hit while casting, the spell can fail. It then costs a quarter of its mana. Canceling it yourself costs nothing.
- Some spells stay active and use concentration. They last until you end them, the caster falls or a hard hit breaks one.
- **Mana does not come back while people are awake.** Sleep, mana potions and some fountains restore it. Spark and Sacred flame cost no mana.
- A quarterstaff makes spells and magical healing 15% stronger. A wand makes spells 15% cheaper.

## Wounds, poison and death

- **Outside a fight, health comes back by itself up to half,** unless someone is bleeding, poisoned or starving. For the rest you need sleep, a potion, a healing spell or Ysolde.
- Someone who reaches zero health falls, and a ring counts down. If nobody treats them before it runs out, they die. Anyone who is free and safe helps automatically. To choose who helps, right-click the wounded person. Bandages make it faster.
- Someone who is stable wakes up after a while. You can also carry them: right-click them or press **E**. The person who carries them is slow and cannot fight.
- Broken bones make people weaker until they heal. They need a splint and days of rest, or treatment by Ysolde.
- **Poison** costs health for about a minute. Dart traps can poison you, and so can goblin scouts and archers from the second floor on. From the third floor on it can get worse. An antidote, the spell Cure Poison or Ysolde cures it. Dwarves resist it.
- The four quick slots at the lower right hold potions, antidotes and bandages. Click one or press **Ctrl** and **1** to **4** to use it. Right-click a potion or an antidote to let that person use it automatically.

If everyone dies, the world stays as it is and you continue with a new person at the frontier camp. Your old equipment lies where your party fell. The new party does not know the old maps, notes and bestiary, but it can find them on the body of the old leader. If someone was recovering at Ysolde's, you continue with them instead.

## People and levels

Everyone is a human, an elf or a dwarf and has an age, a background and one or two traits. The character sheet (**C**) and the page for hiring explain what each of them does. Humans learn faster, elves see far and need less sleep, and dwarves carry more and see best in the dark. The leader matters too: high Charisma makes everyone else hit more often, and low Charisma makes them hit less often. Chests hold more if someone in your party has high Luck.

Your whole party gets experience for killing enemies, opening chests, finding secrets and exploring. The people who did the work get up to 20% more, and that includes healing, protecting others and dealing with locks and traps. When someone can level up, **Level up** appears above their name. Click it, choose a class and an ability, and confirm. You cannot level up while enemies are close.

The classes are Fighter, Ranger, Mage and Cleric. Each person can choose from two or three of them and can mix them. Every class goes up to level 20. At first you learn new abilities, and from class level 8 on you mostly get stronger versions of them. Every fourth level also raises an attribute.

Skills improve with use: weapons, shields, armour, medicine, magic, locks, traps, gathering, crafting and trade. Armour that someone is not used to makes them clumsy, and heavier armour slows down spells.

Press **F3** for the Party window. You can change the order there or choose another leader. The order decides the keys **1** to **9** and who takes over if the leader dies.

## Inventory and equipment

Press **I** to see everything your party carries and what lies nearby. Click an item to see if it is better than what the selected person uses now. You can then equip, drop, take or give it away. Right-click a body to walk there and search it. **Take coins and supplies** picks up everything of that kind nearby, and **Share out supplies** divides supplies evenly.

- You can filter and sort the list, search by name, and mark items as **Favourite**, **Lock** or **Junk**. Locked items cannot be sold or dropped. A trader's **Sell** page has a button that sells all junk.
- To sell several items at once, hold **Ctrl** and click them on the **Sell** page. Hold **Shift** and click to select everything in between, except equipped items and favourites. Locked items stay with you. The button shows the number of items and their total price. If the trader cannot afford them all, the game tells you how many you kept.
- Everyone has two weapon sets. Press **X** to switch. With **Automatic**, they choose the set themselves during a fight.
- Someone who carries too much gets slower. Strength, Constitution and race decide how much a person can carry, and broken bones lower it.
- Weapons, shields and armour can be crude, fine, superior or masterwork. Better ones hit harder or protect more and last longer.
- Equipment gets damaged with use. Badly damaged items are weaker, and a broken shield blocks nothing. Harl repairs everything.
- You cannot change armour during a fight. Changing weapons or giving things away takes a moment and lowers your defence.

## The frontier camp

Right-click someone or press **E** next to them to talk.

- **Marta** sells food and supplies. **Harl** sells weapons and armour and repairs them.
- **Ysolde** heals wounds, broken bones and poison for a price. Someone who is hurt can also stay with her for free and recover while the others go on.
- **Tobin** rents beds. A night there is safe, heals more than a camp and includes a meal.
- **The people at the fire** are for hire. You pay once, and there are no wages. New people arrive over the days. To send someone away, use their character sheet while you are at the frontier camp.

Traders pay less than an item is worth, and they can run out of money. Your party shares one purse. 100 copper (c) are 1 silver (s).

Ysolde, Marta and Tobin also have tasks for you on the **Work** page. It shows the reward and the deadline before you accept. You can do these things before anyone asks you.

## Rest, food and tiredness

Everyone eats one ration a day and gets tired after about 16 hours awake. Hungry and tired people are weaker, but they do not die from it. Tired casters are slower, pay more mana and can keep fewer spells active.

Press **K** to rest anywhere as long as no enemies are close. The window shows what the rest will do before you start, how enemies could get in, and which ones you know of nearby.

- Sleep restores health, stamina and mana, and broken bones heal if they have a splint. A full night fills all mana.
- Enemies and animals can attack while you rest. Someone on watch notices them earlier but gets less sleep.
- Animals cannot open doors. **Wedges** also stop people, who then have to break the door down. **Alarm bells** wake everyone. Marta sells both, and you can make them.
- If you are attacked, you can click **Resume rest** afterwards.
- If you rest for at least 4 hours, the best crafter in your party repairs light damage on equipped items.
- You can turn off wandering monsters in the rules of a world.

## Gathering and making things

Herbs and wood grow around the frontier camp, and there is ore in the abandoned mine on the third floor of Blackroot. Press **E** next to them, choose who helps and how much to take, and click **Start**. They work while you keep playing and pause if they are attacked. To skip ahead, press **K** and click **Wait until the work is done**. Mining without a miner's pick takes three times as long. Herbs grow back, ore does not.

The camp window (**K**) has four more pages:

- **Make** turns materials into bandages, splints, arrows, wedges, alarm bells, antidotes and potions. It shows how long that takes and how often it fails. Materials that others carry count while they are nearby.
- **Repair** fixes equipment with wood, cloth, leather scraps or scrap iron, but not completely.
- **Take apart** destroys an item and gives you some of its materials.
- **Harvest** cuts a heart out of some dead wolves. You have 4 hours and only one try. With herbs it makes a strong healing potion.

## Exploring

Stairs need your whole living party close by, and someone has to carry anyone who cannot walk. Press **E** to use them. Press **Ctrl** and **E** at stairs that lead down to see what you know about the floor below.

- **Blackroot Cavern** is left of where you start. It has five floors, with a goblin captain on the fourth and the king on the fifth. A second exit behind the throne leads back to the frontier camp.
- **Hollowdeep** is close to it and has no last floor. Enemies get stronger with every floor, no matter how strong you are. Every fifth floor has a floor boss. Kill it, and the old shaft at the frontier camp takes you straight to that floor. If you leave a cleared floor alone for two days, new enemies can move in.
- **Locked doors** can be opened with the right key, with lockpicks or by force. Force is loud. Opening doors and breaking walls makes noise too.
- **Cracked walls** hide other rooms. You do not see them right away. If a corridor is a dead end, wait there for a few seconds, and someone may notice one.
- **Traps** appear on the map once someone notices them. Your people step over a known trap, which can go wrong during a fight. Press **E** to disarm it, throw a stone at it or smash it.
- **Fountains and graves** let you choose what to do, and you cannot undo it. You can try to find out more first.
- **The heavy door** of the refuge on the fourth floor of Blackroot can be barred from the inside, so you can rest there safely.

For locks, traps and similar things the window says how hard it is for this person. If someone else is better at it, a button sends them instead. Under **F1**, **Display** you can show exact chances or hide them.

Outside there is day and night. Wolves hunt at night but stay away from the frontier camp. Deer run away, and you can kill them for food. Press **.** to put out your lanterns or light them, and **,** to sneak. Sneaking is slow and quiet, and it ends when you attack. In the dark you see less, but enemies see less of you too.

## Enemies

Enemies do not know where you are until they see or hear you. Doors, spells, heavy armour and above all fighting are loud. A yellow **?** means that someone is suspicious, a red **!** that they are running for help, and **z** that they are asleep.

Goblins call others who can hear them, and a lookout runs to the nearest group, so stop that one first. Walls and closed doors make sounds quieter. Enemies who have seen enough of their friends die may run away. They stay on the floor and can take equipment from your dead while you are gone. Kill the one who has it to get it back.

The captain and the king blow a horn for help when they are hurt. One hard hit stops them from doing that for a few seconds. A red circle on the ground shows where a heavy attack will land, so move out of it.

## Map, journal and log

Press **M** for the map. It shows what you have explored, with stairs, locks, traps, loot, bodies and enemies. Arrows show whether stairs lead up or down. A filled circle is an enemy you can see now, and a ring is where you last saw one. Scroll to zoom, right-drag to move the map, and click to move the camera there. You can add your own marks with notes.

Press **J** for the journal. **Tasks** shows your tasks, how deep you have been and what happened to earlier parties. **Bestiary** has a page for every type of enemy you have seen, and you learn more when you fight it. **Log** lists everything since you opened this world, and **Detailed** shows how damage was worked out. **Memorial** lists everyone who died.

The last events also appear at the left edge of the screen. **Bonuses and penalties** on the character sheet lists everything that makes a person stronger or weaker right now.

## Worlds, settings and saves

**WORLDS** in the main menu lists your worlds. Each one has its own name, seed, rules and saves. The rules cover friendly fire, equipment wear, unlimited arrows, wandering monsters and the attributes of new people. You can change them later under **F1**, **This world**.

Press **F1** for the settings: keys, text size, what is shown on the map, when the game slows down or pauses, and how often it saves.

**F5** saves, and **F2** saves and returns to the main menu. The game also saves when you travel, when you close it, and every 10 minutes outside of fights. If a save fails, the game stays open so that you can try again.

Your saves are in `%APPDATA%\mnb`. Each world has two files that belong together, so always copy both:

| Files | What they are |
|---|---|
| `mud_magick_a.dat`, `mud_magick_b.dat` | The first world |
| `mud_magick_w2a.dat`, `mud_magick_w2b.dat` | The second world, and so on |
| `mud_magick_old1a.dat`, `mud_magick_old1b.dat` | The backup of a world you deleted. Later ones have higher numbers |
| `mud_magick_prefs.dat` | Your settings |

**DELETE** in the list of worlds asks first and keeps a backup. To get a deleted world back, close the game and rename both files to a free pair, for example `mud_magick_w5a.dat` and `mud_magick_w5b.dat`.

Saves from every earlier version still open and gain the newer features. A few things to know about them:

- People from before races existed become elves, because that is what they look like.
- Places you visited in version 0.2.0 stay open ground without walls, darkness or a river.
- A save from the very first version continues at the frontier camp. The original is kept as `mud_magick_phase1.dat`.
- Older versions of the mod may not open newer saves, and later versions may not open the saves of this prototype.
