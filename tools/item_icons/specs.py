"""Per-item art direction: object, backdrop mood, effect, and colours.

Entry: id -> (shape, backdrop, effect or None, params). See shapes.py for params.
"""
from draw import hx

# backdrop: (centre colour, edge colour, accent light)
BG = {
    "ad": (hx("4a1c14"), hx("120605"), hx("ff8a4a")),
    "crit": (hx("4a3410"), hx("140c04"), hx("ffcc5a")),
    "as": (hx("3e3a12"), hx("100e04"), hx("f4e46a")),
    "ap": (hx("2e1c5a"), hx("0a0618"), hx("b48aff")),
    "mana": (hx("123064"), hx("040a1c"), hx("6ab8ff")),
    "tank": (hx("1c3a24"), hx("050f07"), hx("7ae08a")),
    "armor": (hx("383a40"), hx("0c0c10"), hx("d8dce8")),
    "mr": (hx("232a52"), hx("070816"), hx("9ab0ff")),
    "sup": (hx("10404a"), hx("041214"), hx("7affe6")),
    "fire": (hx("4e1e0a"), hx("140602"), hx("ff9a3a")),
    "frost": (hx("123a50"), hx("030d14"), hx("a8eaff")),
    "void": (hx("2c0e40"), hx("09030f"), hx("d06aff")),
    "holy": (hx("4a3e14"), hx("120f04"), hx("ffeaa0")),
    "nature": (hx("1c401a"), hx("050f04"), hx("a8ff7a")),
    "chem": (hx("26400e"), hx("080f03"), hx("b6ff3a")),
    "shadow": (hx("181826"), hx("040408"), hx("8a8ab8")),
    "blood": (hx("4a0c12"), hx("120203"), hx("ff4a5a")),
    "neutral": (hx("2a2e38"), hx("08090c"), hx("c8d0e0")),
    "storm": (hx("1e2a4a"), hx("05070f"), hx("8ae0ff")),
    "gold": (hx("4a3a12"), hx("120d03"), hx("ffd86a")),
}

# colours
STEEL = hx("cfd8e3")
GOLD = hx("e8b64a")
SILVER = hx("e4e8f0")
BRONZE = hx("b07a3c")
DARK = hx("454b58")
BLACK = hx("2a2a34")
RED = hx("e8323f")
BLOODC = hx("c01a2a")
ORANGE = hx("ff7a2a")
YELLOW = hx("ffd84a")
GREEN = hx("4ad86a")
TOXIC = hx("9aff3a")
TEAL = hx("3ae0c8")
CYAN = hx("5ad8ff")
BLUE = hx("3a7aff")
PURPLE = hx("a050ff")
VIOLET = hx("7a3aff")
PINK = hx("ff6ab0")
WHITE = hx("f4f4f8")
ICE = hx("a8eaff")
JADE = hx("3ac08a")


def S(_shape, bg, fx=None, **p):
    return (_shape, bg, fx, p)


SPECS = {
    # ---- starters / components ---------------------------------------------------------
    "long_sword": S("sword", "ad", None, m=STEEL, a=BRONZE),
    "b_f_sword": S("sword", "ad", None, v="great broad", m=SILVER, a=GOLD, g=RED),
    "pickaxe": S("pickaxe", "ad", None, m=STEEL),
    "dagger": S("dagger", "as", None, m=STEEL, a=BRONZE),
    "recurve_bow": S("bow", "as", None, m=hx("9a6a3a"), a=BRONZE),
    "cloak_of_agility": S("cloak", "crit", None, m=hx("c8a040"), a=GOLD),
    "amplifying_tome": S("book", "ap", None, m=hx("3c4fb0"), g=hx("8aa8ff")),
    "blasting_wand": S("wand", "ap", "arcane", g=ORANGE, glow=hx("ff9a5a")),
    "needlessly_large_rod": S("rod", "ap", "arcane", g=hx("c06aff")),
    "ruby_crystal": S("crystal", "blood", None, g=RED, glow=hx("ff5a6a")),
    "sapphire_crystal": S("crystal", "mana", None, g=BLUE),
    "cloth_armor": S("armor", "armor", None, v="cloth", m=hx("b89a70"), a=BRONZE),
    "chain_vest": S("armor", "armor", None, v="chain", m=STEEL, a=DARK),
    "null_magic_mantle": S("cloak", "mr", None, m=hx("4a5ac0"), a=SILVER),
    "negatron_cloak": S("cloak", "mr", "arcane", m=hx("2a3a8a"), a=SILVER, g=CYAN),
    "giants_belt": S("belt", "tank", None, m=hx("8a5a3a"), g=RED),
    "faerie_charm": S("ring", "mana", "sparkle", a=SILVER, g=hx("7ae0ff")),
    "rejuvenation_bead": S("bead", "tank", None, g=GREEN),
    "boots": S("boots", "neutral", None, m=hx("7a4a2a"), a=BRONZE),
    "dorans_blade": S("sword", "ad", None, v="short", m=STEEL, a=hx("a04030"), g=RED),
    "dorans_ring": S("ring", "ap", None, a=hx("c0c8d8"), g=hx("4a8aff")),
    "dorans_shield": S("shield", "tank", None, v="round", m=hx("8a5a3a"), a=STEEL),
    "dark_seal": S("seal", "void", None, m=hx("2a1a3a"), g=hx("b04aff")),
    "cull": S("scythe", "gold", None, m=STEEL, a=hx("6a4a2a"), e=GOLD, scale=0.8),
    "health_potion": S("potion", "blood", None, g=RED),
    "refillable_potion": S("potion", "blood", None, v="refill", g=hx("ff6a3a")),
    "corrupting_potion": S("potion", "void", "void", v="skull", g=PURPLE),
    "control_ward": S("eye_ward", "blood", None, e=RED),
    "elixir_of_iron": S("potion", "armor", None, v="elixir", g=hx("aab2c4")),
    "elixir_of_sorcery": S("potion", "ap", "arcane", v="elixir", g=hx("5a7aff")),
    "elixir_of_wrath": S("potion", "blood", "fire", v="elixir", g=hx("ff4a2a")),
    "emberknife": S("dagger", "fire", "fire", m=hx("ffb070"), a=BLACK, e=ORANGE, glow=ORANGE),
    "hailblade": S("dagger", "frost", "frost", m=ICE, a=hx("4a6a8a"), e=CYAN),
    "scorchclaw_pup": S("egg", "fire", "fire", v="flame", m=hx("ff9a5a")),
    "gustwalker_hatchling": S("egg", "sup", "sparkle", m=hx("7ae6d8")),
    "mosstomper_seedling": S("egg", "nature", "nature", v="leaf", m=hx("8ac06a")),
    "tear_of_the_goddess": S("crystal", "mana", "sparkle", v="tear", g=hx("5aa8ff")),
    "kindlegem": S("crystal", "tank", None, v="cluster", g=hx("ff7a4a"), glow=hx("ff9a6a")),
    "lost_chapter": S("book", "mana", None, m=hx("2a4a9a"), g=CYAN, v="clasp"),
    "aether_wisp": S("orb", "ap", "arcane", g=hx("8ad0ff")),
    "fiendish_codex": S("book", "void", None, m=hx("6a1a2a"), emb="eye", g=RED),
    "oblivion_orb": S("orb", "void", "void", g=hx("6a2aa0")),
    "glacial_buckler": S("shield", "frost", "frost", v="round", m=hx("7ac0e0"), a=SILVER),
    "bramble_vest": S("armor", "nature", None, v="bramble", m=hx("7a6a4a"), a=BRONZE, e=hx("8a9a5a")),
    "spectres_cowl": S("cloak", "mr", None, m=hx("6a2a3a"), a=SILVER, e=RED),
    "winged_moonplate": S("wing", "tank", "sparkle", v="pair plate", m=hx("e8f0ff"), g=hx("b0d8ff")),
    "aegis_of_the_legion": S("shield", "mr", None, v="kite", m=hx("2a4aa0"), a=GOLD, emb="cross", g=CYAN),
    "phage": S("hammer", "blood", None, m=hx("b03a3a"), a=hx("4a2a1a"), g=RED),
    "sheen": S("star", "mana", "sparkle", e=hx("8ae0ff")),
    "kircheis_shard": S("dagger", "storm", "storm", m=hx("c0e0ff"), a=DARK, e=hx("ffe86a")),
    "caulfields_warhammer": S("hammer", "ad", None, m=STEEL, a=WOOD if False else hx("8a5a30"), g=hx("ff9a4a")),
    "serrated_dirk": S("dagger", "ad", None, v="serrated", m=hx("a8b0c0"), a=BLACK),
    "vampiric_scepter": S("wand", "blood", "blood", m=hx("4a1018"), g=RED, glow=RED),
    "zeal": S("bolt", "as", "storm", e=YELLOW),
    "rageknife": S("dagger", "fire", None, m=hx("e8c0a0"), a=hx("6a1a1a"), e=ORANGE),
    "hearthbound_axe": S("axe", "ad", None, m=STEEL, g=ORANGE),
    "noonquiver": S("bow", "gold", "sun", m=hx("c8a050"), a=GOLD, e=YELLOW),
    "tiamat": S("axe", "ad", None, v="double", m=STEEL, g=hx("ff8a3a")),
    "hextech_alternator": S("gear", "storm", None, m=BRONZE, e=CYAN),
    "blighting_jewel": S("gemstone", "void", "void", g=hx("b04aff"), a=hx("6a7a4a")),
    "forbidden_idol": S("idol", "sup", "sparkle", e=hx("7affe6")),
    "bandleglass_mirror": S("mirror", "mana", "sparkle", g=hx("9ad8ff")),
    "seekers_armguard": S("bracer", "ap", None, m=hx("c8a070"), g=hx("8a6aff"), a=GOLD),
    "verdant_barrier": S("shield", "nature", "nature", v="kite", m=hx("2a8a4a"), a=hx("c8b070"), emb="leaf"),
    "crystalline_bracer": S("bracer", "tank", None, m=hx("9ae0ff"), g=GREEN),
    "catalyst_of_aeons": S("crystal", "tank", "arcane", v="cluster", g=hx("8a6aff"), glow=hx("8ae08a")),
    "ironspike_whip": S("whip", "ad", None, m=DARK),
    "chalice_of_blessing": S("chalice", "sup", "holy", g=hx("7ae0ff"), fxc=hx("ffeaa0")),
    "lifewell_pendant": S("pendant", "tank", None, shape="leaf", g=GREEN),
    "leeching_leer": S("mask", "void", None, m=hx("4a2a5a"), e=RED, g=RED),
    "stopwatch": S("stopwatch", "gold", None),
    "chempunk_chainsword": S("chainsword", "chem", "chem", e=TOXIC, glow=TOXIC),
    "executioners_calling": S("axe", "blood", None, m=hx("8a8a9a"), a=BLACK, e=RED),
    "bamis_cinder": S("flame", "fire", "fire", e=ORANGE),
    "winters_approach": S("crystal", "frost", "frost", v="tear", g=ICE, a=SILVER),
    "fimbulwinter": S("snowflake", "frost", "frost", e=ICE),
    "manamune": S("sword", "mana", "sparkle", m=hx("a8c8ff"), a=GOLD, g=BLUE, e=CYAN),
    "muramana": S("sword", "mana", "arcane", v="great", m=hx("c8e0ff"), a=GOLD, g=CYAN, e=hx("8ae8ff")),
    "archangels_staff": S("staff", "mana", "sparkle", top="crystal", g=BLUE, m=hx("e8e0d0")),
    "seraphs_embrace": S("staff", "holy", "holy", top="wings", g=hx("7ad8ff"), m=hx("f0e8d8"), a=GOLD),
    "mejais_soulstealer": S("seal", "void", "void", v="soul", m=hx("3a1a4a"), g=hx("d04aff")),
    "quicksilver_sash": S("cloak", "mr", None, v="sash", m=hx("3a4a8a"), a=SILVER, t=hx("e0e8ff")),
    "edge_of_night": S("dagger", "shadow", "shadow", m=hx("4a4a6a"), a=BLACK, e=hx("8a8aff")),
    "eclipse": S("sword", "shadow", "void", m=hx("2a2a3a"), a=hx("d0d8e8"), g=hx("ffe8a0"), e=hx("ffe8a0"), guard="crescent"),
    "duskblade_of_draktharr": S("dagger", "shadow", "shadow", v="curved", m=hx("2a2e3a"), a=hx("6a2a3a"), e=RED),

    # ---- AD / crit / attack speed -------------------------------------------------------
    "infinity_edge": S("sword", "crit", "sparkle", v="great broad", m=hx("ffe8a0"), a=GOLD, g=hx("3ad8ff"), e=hx("fff0b0")),
    "bloodthirster": S("sword", "blood", "blood", v="broad", m=hx("d8d0d0"), a=hx("6a0a14"), g=RED, e=RED, guard="wings"),
    "blade_of_the_ruined_king": S("sword", "frost", "shadow", m=hx("7ae0c8"), a=hx("2a3a3a"), g=hx("3affc0"), e=hx("8affe0"), guard="spiky"),
    "black_cleaver": S("axe", "shadow", "void", v="double", m=hx("3a3a4a"), a=BLACK, e=RED, g=RED),
    "deaths_dance": S("sword", "blood", "shadow", v="curved", m=hx("c8c8d8"), a=hx("3a0a1a"), g=hx("ff2a4a")),
    "divine_sunderer": S("sword", "holy", "holy", v="great", m=hx("fff4d8"), a=GOLD, g=hx("ffe8a0"), e=hx("fff0b0"), guard="wings"),
    "essence_reaver": S("sword", "mana", "arcane", v="broad", m=hx("b8c8f0"), a=hx("2a3a7a"), g=BLUE, e=CYAN),
    "lord_dominiks_regards": S("bow", "ad", None, m=hx("6a4a3a"), a=SILVER, g=RED, f=hx("2a2a3a")),
    "mortal_reminder": S("sword", "shadow", None, v="broad", m=hx("a8a8b8"), a=BLACK, g=hx("8a1a2a")),
    "maw_of_malmortius": S("sword", "void", "void", v="broad", m=hx("6a4a8a"), a=hx("3a2a4a"), g=hx("ff3a8a"), e=hx("c06aff")),
    "the_collector": S("cannon", "gold", "sparkle", m=GOLD, a=hx("4a3a2a"), scale=0.82),
    "seryldas_grudge": S("sword", "frost", "frost", v="curved", m=ICE, a=hx("3a4a6a"), g=CYAN, guard="crescent"),
    "youmuus_ghostblade": S("sword", "shadow", "shadow", m=hx("8ad8c8"), a=BLACK, g=hx("3affd0"), e=hx("8affe0")),
    "sanguine_blade": S("sword", "blood", "blood", v="curved", m=hx("e0d8d8"), a=hx("5a0a10"), g=RED, guard="crescent"),
    "phantom_dancer": S("twin_daggers", "crit", "sparkle", m=hx("e8f0ff"), a=hx("6a6a8a"), g=hx("ffcc5a")),
    "silvermere_dawn": S("sword", "holy", "holy", m=hx("f0f4ff"), a=hx("d8c8a0"), g=hx("8ae0ff"), guard="wings"),
    "trinity_force": S("sword", "gold", "sparkle", v="great", m=hx("ffe4a0"), a=GOLD, g=hx("ff4a8a"), e=hx("fff0a0"), guard="spiky"),
    "goredrinker": S("axe", "blood", "blood", v="double", m=hx("b03a3a"), a=hx("4a1a1a"), g=RED),
    "wits_end": S("sword", "void", "arcane", v="serrated", m=hx("a0a8c8"), a=hx("4a2a5a"), g=PURPLE, e=hx("c08aff")),
    "stormrazor": S("sword", "storm", "storm", m=hx("c0e0ff"), a=DARK, g=YELLOW, e=hx("ffe86a")),
    "hexdrinker": S("sword", "mr", "arcane", m=hx("a8b0d0"), a=GOLD, g=hx("ff9a3a"), e=hx("ffc06a")),
    "guinsoos_rageblade": S("sword", "fire", "fire", v="broad", m=hx("ffb08a"), a=hx("4a2a1a"), g=ORANGE, e=hx("ffd06a")),
    "mercurial_scimitar": S("scimitar", "mr", None, m=SILVER, a=GOLD, g=CYAN),
    "navori_quickblades": S("twin_daggers", "crit", "sparkle", m=hx("ffe8b0"), a=hx("4a3a5a"), g=hx("5ad8ff")),
    "serpents_fang": S("jaw", "chem", "chem", m=hx("d8e8c0"), e=TOXIC, g=GREEN),
    "axiom_arc": S("dagger", "shadow", "arcane", v="curved", m=hx("c8d8ff"), a=BLACK, e=hx("8ab8ff")),
    "statikk_shiv": S("dagger", "storm", "storm", m=hx("e0f0ff"), a=GOLD, e=YELLOW, g=YELLOW),
    "spear_of_shojin": S("spear", "storm", "storm", v="glaive", m=hx("d8e4ff"), a=hx("3a2a5a"), g=CYAN, ribbon=hx("5a8aff")),
    "umbral_glaive": S("spear", "shadow", "shadow", v="glaive", m=hx("3a3a4a"), a=BLACK, g=hx("8a3aff")),
    "kraken_slayer": S("spear", "storm", "water", v="trident", m=hx("8ae0e0"), a=hx("2a4a5a"), g=TEAL),
    "last_whisper": S("spear", "ad", None, m=STEEL, a=hx("5a3a2a"), ribbon=RED),
    "immortal_shieldbow": S("bow", "crit", "sparkle", m=hx("e8c070"), a=GOLD, g=hx("ffe86a"), e=YELLOW),
    "runaans_hurricane": S("bow", "storm", "storm", m=hx("6ac0a0"), a=SILVER, g=CYAN, f=hx("e0f0ff")),
    "rapid_firecannon": S("cannon", "storm", "storm", m=hx("8a8a9a"), a=hx("3a3a4a"), t=YELLOW),
    "stridebreaker": S("axe", "ad", "storm", v="double", m=hx("b89a70"), a=DARK, g=CYAN),
    "titanic_hydra": S("axe", "tank", None, v="double", m=hx("c8a070"), a=hx("3a2a1a"), g=hx("ff9a3a")),
    "ravenous_hydra": S("axe", "blood", "blood", v="double", m=hx("c0c0d0"), a=hx("3a0a0a"), g=RED),
    "hullbreaker": S("hammer", "ad", None, m=hx("7a6a5a"), a=hx("4a3a2a"), g=hx("5ad8ff"), t=BRONZE),
    "prowlers_claw": S("claw", "shadow", "shadow", m=hx("a8a8b8"), a=BLACK, g=RED),
    "chemtech_putrifier": S("book", "chem", "chem", m=hx("3a6a2a"), emb="rune", a=hx("c0c0a0"), g=TOXIC),
    "galeforce": S("wing", "storm", "storm", v="pair", m=hx("d8f0ff"), g=CYAN),
    "kircheis_shard_alt": None,

    # ---- AP ---------------------------------------------------------------------------
    "ludens_tempest": S("orb", "storm", "storm", v="ring", g=hx("5ab8ff"), a=GOLD),
    "liandrys_anguish": S("mask", "fire", "fire", m=hx("4a3a3a"), e=ORANGE, g=hx("ff5a2a")),
    "everfrost": S("crystal", "frost", "frost", v="cluster", g=ICE),
    "night_harvester": S("scythe", "void", "void", m=hx("3a3a5a"), e=hx("c06aff"), g=PURPLE),
    "riftmaker": S("orb", "void", "void", v="ring", g=hx("c04aff"), a=hx("6a4a8a")),
    "crown_of_the_shattered_queen": S("crown", "ap", "sparkle", v="shatter", g=hx("c06aff")),
    "hextech_rocketbelt": S("rocket", "storm", None, m=BRONZE, e=CYAN),
    "rabadons_deathcap": S("hat", "ap", "sparkle", m=hx("4a3aa0"), g=hx("ff4a7a")),
    "void_staff": S("staff", "void", "void", top="orb", m=hx("3a2a4a"), a=hx("8a6aa0"), g=hx("b04aff")),
    "zhonyas_hourglass": S("hourglass", "gold", "sparkle"),
    "lich_bane": S("wand", "ap", "arcane", m=hx("2a3a6a"), g=hx("6ad8ff"), glow=hx("8ad0ff")),
    "morellonomicon": S("book", "void", "fire", m=hx("4a1a2a"), emb="skull", e=hx("ff3a3a"), a=hx("c0a060")),
    "rod_of_ages": S("staff", "mana", "arcane", top="crystal", m=hx("6a4a3a"), g=hx("6a8aff")),
    "cosmic_drive": S("orb", "ap", "sparkle", v="ring", g=hx("ff8ad8"), a=hx("8ad8ff")),
    "demonic_embrace": S("book", "fire", "fire", m=hx("3a1a1a"), emb="eye", g=ORANGE, a=hx("8a6a4a")),
    "horizon_focus": S("orb", "gold", "sparkle", v="stand", g=hx("ffb04a")),
    "imperial_mandate": S("book", "gold", "holy", m=hx("6a2a4a"), emb="rune", g=hx("ff7ab0")),
    "shadowflame": S("flame", "void", "void", e=hx("c04aff")),
    "nashors_tooth": S("jaw", "void", "void", m=hx("e8e0d0"), e=PURPLE),
    "staff_of_flowing_water": S("staff", "sup", "water", top="orb", m=hx("4a7a8a"), g=hx("5ae0ff")),
    "rylais_crystal_scepter": S("staff", "frost", "frost", top="crystal", m=hx("4a5a7a"), a=SILVER, g=ICE),
    "banshees_veil": S("cloak", "mr", "arcane", v="veil", m=hx("4a3a8a"), a=SILVER, e=hx("c8a0ff")),
    "ardent_censer": S("censer", "holy", "holy", e=hx("ffb43a")),
    "moonstone_renewer": S("plate_star", "sup", "sparkle", sym="moon", g=hx("ff9ae0"), a=SILVER),
    "echoes_of_helia": S("plate_star", "holy", "holy", g=hx("ffe8a0"), a=hx("c8b080")),
    "shurelyas_battlesong": S("plate_star", "gold", "sparkle", g=hx("ff6a6a"), a=GOLD),
    "redemption": S("lantern", "holy", "holy", e=hx("ffe9a0")),
    "mikaels_blessing": S("chalice", "holy", "holy", a=hx("f0f0ff"), g=hx("ffe8a0"), e=hx("7ad8ff")),
    "staff_of_flowing_water_alt": None,
    "zekes_convergence": S("plate_star", "frost", "fire", g=hx("ff7a3a"), a=hx("8ad8ff")),
    "knights_vow": S("shield", "holy", None, v="kite", m=hx("e8e0c8"), a=GOLD, emb="cross", g=hx("4a8aff")),
    "locket_of_the_iron_solari": S("pendant", "gold", "sun", a=GOLD, g=hx("ffb43a"), gshape="hex"),
    "radiant_virtue": S("plate_star", "holy", "sun", g=hx("ffe86a"), a=GOLD),

    # ---- tank -------------------------------------------------------------------------
    "sunfire_aegis": S("shield", "fire", "sun", v="round", m=hx("c06a2a"), a=GOLD, emb="sun", g=ORANGE),
    "frostfire_gauntlet": S("gauntlet", "frost", "fire", m=hx("a8d8f0"), g=ORANGE, e=ICE),
    "iceborn_gauntlet": S("gauntlet", "frost", "frost", m=hx("c0e8ff"), g=CYAN, e=ICE),
    "turbo_chemtank": S("gear", "chem", "chem", m=hx("6a8a4a"), e=TOXIC),
    "jaksho_the_protean": S("scales", "void", "void", m=hx("6a5a8a"), e=hx("d06aff")),
    "heartsteel": S("heart", "blood", None, v="steel", g=hx("ff3a5a")),
    "evenshroud": S("shield", "shadow", "shadow", v="kite", m=hx("3a3a5a"), a=SILVER, emb="face", e=hx("ff6a8a")),
    "randuins_omen": S("shield", "armor", None, v="round", m=hx("6a5a4a"), a=STEEL),
    "gargoyle_stoneplate": S("scales", "armor", None, m=hx("8a8a7a"), e=hx("ffb43a")),
    "spirit_visage": S("shield", "sup", "sparkle", v="kite", m=hx("2a6a6a"), a=SILVER, emb="face", e=hx("7affe6")),
    "dead_mans_plate": S("armor", "shadow", None, v="dead", m=hx("8a8a98"), a=hx("4a4a5a"), g=RED),
    "frozen_heart": S("heart", "frost", "frost", g=hx("6ad0ff"), glow=ICE),
    "warmogs_armor": S("armor", "tank", None, m=hx("6a8a5a"), a=GOLD, g=GREEN),
    "thornmail": S("armor", "armor", None, v="thorns", m=hx("9a9aa8"), a=DARK, e=STEEL),
    "wardens_mail": S("armor", "armor", None, v="plate", m=STEEL, a=STEEL),
    "abyssal_mask": S("mask", "void", "void", m=hx("2a3a5a"), e=hx("ff4ab0")),
    "force_of_nature": S("cloak", "nature", "nature", m=hx("3a7a3a"), a=hx("c8b070"), g=GREEN),
    "anathemas_chains": S("chain", "void", "void", m=DARK, e=hx("c03aff")),
    "steraks_gage": S("gauntlet", "blood", None, m=hx("b8a890"), g=RED),
    "guardian_angel": S("wing", "holy", "holy", v="pair", m=hx("fff8e8"), g=hx("ffe07a")),
    "zekes_alt": None,

    # ---- boots ------------------------------------------------------------------------
    "berserkers_greaves": S("boots", "as", None, v="spikes laces", m=hx("8a3a2a"), a=BRONZE, g=YELLOW),
    "boots_of_swiftness": S("boots", "sup", None, v="wings", m=hx("6a8aa0"), a=SILVER),
    "ionian_boots_of_lucidity": S("boots", "mana", None, v="swirl", m=hx("3a5a9a"), a=GOLD, e=CYAN),
    "mercurys_treads": S("boots", "mr", None, v="fur", m=hx("5a4a7a"), a=SILVER, g=CYAN),
    "mobility_boots": S("boots", "gold", None, v="wings", m=hx("c09a50"), a=GOLD),
    "plated_steelcaps": S("boots", "armor", None, v="plated", m=hx("5a4a3a"), a=STEEL),
    "sorcerers_shoes": S("boots", "ap", "arcane", v="swirl", m=hx("5a3a9a"), a=GOLD, e=hx("d08aff")),
    "sanguine_treads": S("boots", "blood", "blood", v="spikes", m=hx("6a1a22"), a=GOLD, g=RED),
    "pithing_needle": S("wand", "mr", "sparkle", m=SILVER, a=hx("8a8aa0"), g=hx("e0e8ff")),
}

# items that the table above names under a different spelling, or placeholders to drop
for k in [k for k, v in SPECS.items() if v is None]:
    del SPECS[k]
