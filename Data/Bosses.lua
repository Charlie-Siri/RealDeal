-- The bosses that drop Tarnished Undermine Reals in WoW Forever, once a day per character.
-- Boss list and counts: Method's WoW Forever guide (Dec 2026), cross-checked with Zockify's multi-drop table.
-- NPC IDs: QuestieDB's Forever database. Bosses fought together (Morphaz & Hazzas...) are one encounter: one claim.
-- The addon also learns any boss it sees drop a Real that isn't listed here (RealDealDB.learned).
--
-- { key, name, reals, npcs = { npcID, ... } }
local _, ns = ...

ns.CURRENCY = 3469
ns.CURRENCY_NAME = "Tarnished Undermine Real"

ns.Dungeons = {
    { name = "Blackrock Depths", instanceIDs = { 230 }, bosses = {
        { "fineous", "Fineous Darkvire", 1, { 9056 } },
        { "incendius", "Lord Incendius", 1, { 9017 } },
        { "baelgar", "Bael'Gar", 1, { 9016 } },
        { "angerforge", "General Angerforge", 1, { 9033 } },
        { "argelmach", "Golem Lord Argelmach", 1, { 8983 } },
        { "hurley", "Hurley Blackbreath", 1, { 9537 } },
        { "phalanx", "Phalanx", 1, { 9502 } },
        { "flamelash", "Ambassador Flamelash", 1, { 9156 } },
        { "magmus", "Magmus", 1, { 9938 } },
        { "thaurissan", "Emperor Dagran Thaurissan", 2, { 9019 } },
    } },
    { name = "Lower Blackrock Spire", instanceIDs = { 229 }, bosses = {
        { "omokk", "Highlord Omokk", 1, { 9196 } },
        { "voshgajin", "Shadow Hunter Vosh'gajin", 1, { 9236 } },
        { "voone", "War Master Voone", 1, { 9237 } },
        { "smolderweb", "Mother Smolderweb", 1, { 10596 } },
        { "urok", "Urok Doomhowl", 1, { 10584 } },
        { "halycon", "Halycon", 1, { 10220 } },
        { "gizrul", "Gizrul the Slavener", 1, { 10268 } },
        { "wyrmthalak", "Overlord Wyrmthalak", 3, { 9568 } },
    } },
    { name = "Upper Blackrock Spire", instanceIDs = { 229 }, bosses = {
        { "emberseer", "Pyroguard Emberseer", 1, { 9816 } },
        { "rend", "Warchief Rend Blackhand", 1, { 10429 } },
        { "beast", "The Beast", 1, { 10430 } },
        { "drakkisath", "General Drakkisath", 3, { 10363 } },
    } },
    { name = "Dire Maul East", instanceIDs = { 429 }, bosses = {
        { "pusillin", "Pusillin", 1, { 14354 } },
        { "zevrim", "Zevrim Thornhoof", 1, { 11490 } },
        { "hydrospawn", "Hydrospawn", 1, { 13280 } },
        { "lethtendris", "Lethtendris", 1, { 14327 } },
        { "alzzin", "Alzzin the Wildshaper", 1, { 11492 } },
    } },
    { name = "Dire Maul West", instanceIDs = { 429 }, bosses = {
        { "tendris", "Tendris Warpwood", 1, { 11489 } },
        { "kalendris", "Magister Kalendris", 1, { 11487 } },
        { "illyanna", "Illyanna Ravenoak", 1, { 11488 } },
        { "immolthar", "Immol'thar", 1, { 11496 } },
        { "tortheldrin", "Prince Tortheldrin", 1, { 11486 } },
    } },
    { name = "Dire Maul North", instanceIDs = { 429 }, bosses = {
        { "gordok", "King Gordok", 3, { 11501 } },
    } },
    { name = "Scholomance", instanceIDs = { 289 }, bosses = {
        { "kirtonos", "Kirtonos the Herald", 1, { 10506 } },
        { "jandice", "Jandice Barov", 1, { 10503 } },
        { "rattlegore", "Rattlegore", 1, { 11622 } },
        { "marduk", "Marduk Blackpool", 1, { 10433 } },
        { "vectus", "Vectus", 1, { 10432 } },
        { "ras", "Ras Frostwhisper", 1, { 10508 } },
        { "malicia", "Instructor Malicia", 1, { 10505 } },
        { "theolen", "Doctor Theolen Krastinov", 1, { 11261 } },
        { "polkelt", "Lorekeeper Polkelt", 1, { 10901 } },
        { "ravenian", "The Ravenian", 1, { 10507 } },
        { "alexei", "Lord Alexei Barov", 1, { 10504 } },
        { "illucia", "Lady Illucia Barov", 1, { 10502 } },
        { "gandling", "Darkmaster Gandling", 1, { 1853 } },
    } },
    { name = "Stratholme", instanceIDs = { 329 }, bosses = {
        { "unforgiven", "The Unforgiven", 1, { 10516 } },
        { "timmy", "Timmy the Cruel", 1, { 10808 } },
        { "malor", "Malor the Zealous", 1, { 11032 } },
        { "malown", "Postmaster Malown", 1, { 11143 } },
        { "ezra", "Ezra Grimm", 1, { 11058 } },
        { "willey", "Cannon Master Willey", 1, { 10997 } },
        { "galford", "Archivist Galford", 1, { 10811 } },
        { "balnazzar", "Balnazzar", 1, { 10813 } },
        { "nerubenkan", "Nerub'enkan", 1, { 10437 } },
        { "anastari", "Baroness Anastari", 1, { 10436 } },
        { "maleki", "Maleki the Pallid", 1, { 10438 } },
        { "barthilas", "Magistrate Barthilas", 1, { 10435 } },
        { "ramstein", "Ramstein the Gorger", 1, { 10439 } },
        { "rivendare", "Baron Rivendare", 2, { 10440 } },
    } },
    -- Forever's Temple of Atal'Hakkar: classic NPC IDs plus the rebuilt (2xxxxx) ones the database also has.
    { name = "Sunken Temple", instanceIDs = { 109 }, names = { "The Temple of Atal'Hakkar", "Sunken Temple" }, bosses = {
        { "atalalarion", "Atal'alarion", 1, { 8580, 218624 } },
        { "morphaz", "Morphaz & Hazzas", 1, { 5719, 5722, 221942, 221943 } },
        { "jammalan", "Jammal'an & Ogom", 1, { 5710, 5711, 218721, 218718 } },
        { "dreamscythe", "Dreamscythe & Weaver", 1, { 5721, 5720, 220833, 220864 } },
        { "eranikus", "Shade of Eranikus", 1, { 5709, 218571 } },
        { "hakkar", "Avatar of Hakkar", 1, { 8443, 221394 } },
    } },
    -- New in Forever.
    { name = "Blackmaw Hold", names = { "Blackmaw Hold" }, bosses = {
        { "impaan", "Impaan the Imprisoner", 1, { 247206 } },
        { "bonesnout", "Bonesnout the Unbroken", 1, { 247198 } },
        { "withermaw", "Withermaw", 1, { 247195 } },
        { "bloodmane", "Elder Shaman Bloodmane", 1, { 247209 } },
        { "behemoth", "Blackmaw Behemoth", 1, { 247207 } },
        { "unboundspirit", "Unbound Spirit", 1, { 247231 } },
        { "varrox", "Varrox Bleakhoof", 1, { 247234 } },
    } },
    { name = "Shaper's Terrace", names = { "Shaper's Terrace" }, bosses = {
        { "titanosaur", "Titanosaur", 1, { 253201 } },
        { "venomridge", "Venomridge", 1, { 261813 } },
        { "thunderhoof", "Thunderhoof", 1, { 261812 } },
        { "matriarch", "Direhorn Matriarch", 1, { 262127 } },
        { "izharel", "Izha'Rel & Tor'Rel", 1, { 253218, 261811 } },
        { "nanaya", "Nanaya", 1, { 261809 } },
    } },
}
