/* =============================================================
   bardic_insult_hud.lsl  --  "The Bard's Tongue"
   A HUD that scans nearby avatars and hurls procedurally
   generated bardic insults at a chosen mark.

   REVISION: 7
   CHANGES:
     r7 - Removed the "Flyting" register entirely (gen_flyting + the FLY_*
          and SH_* banks + ucfirst/an/fly_sire). Flyting is a contest, not a
          one-off jab -- it lives in its own duel (bardic_flyting_duel.lsl)
          now, so a fire-once flyting was redundant AND its heavy banks were
          pushing this script into a Stack-Heap Collision at runtime. Five
          registers remain: Mock-Epic, Couplet, Bawdy, Mockery, Surreal
          (renumbered 0-4). Frees significant heap.
     r6 - This script is now the shell/front-door of the HUD. Main menu
          gains a "Duel!" button that hands off to the sibling
          bardic_flyting_duel.lsl (same prim) via link_message on
          BARD_BUS ("duel.start"). This script keeps the touch; the duel
          script no longer has its own touch_start, so one touch = one menu.
     r5 - Flyting rework: it now reads as flyting (a contest), not a
          one-off jab. The old kit-only line ("Thou artless, beef-witted
          flap-dragon!") is replaced by gen_flyting(), which frames the
          kit with the bard's own boast, the mark's cowardice/low birth,
          and a closing challenge -- four template shapes, Scots/Norse
          manner. New banks: FLY_OPEN, FLY_BOAST, FLY_ACCUSE, FLY_SIRE,
          FLY_NIGHT, FLY_CLOSE. SH_A1/A2/N kit banks topped up. New
          helpers ucfirst()/an()/fly_sire(). Name + anonymous handled
          per template.
     r4 - Name-optional delivery (anonymous variants per register),
          paginated scan picker with wrap-around (plugin_animate
          slot layout), juicier banks for the older four registers.
     r3 - Added Surreal register (sixth style).
     r2 - Expanded vicious mockery bank with existential tier.
     r1 - Initial build. Five registers (Shakespearean flyting,
          mock-heroic, rhyming couplet, bawdy tavern, vicious
          mockery). Sensor targeting, private preview + confirm,
          local-chat delivery.

   NOTES:
     - Attachments speak as the object, so lines appear as
       "<object name>: ...". This is intentional / on-theme.
     - Rhyming couplets keep the rhyme in fixed end-words; only
       the interior slots vary. Procedural, but never off-rhyme.
   ============================================================= */

/* ---------- Registers ---------- */
/* Flyting is its own duel mini-game (bardic_flyting_duel.lsl) now, so the
   one-off "Flyting" register is gone from the insult HUD. */
integer REG_HEROIC = 0;
integer REG_RHYME  = 1;
integer REG_BAWDY  = 2;
integer REG_MOCK   = 3;
integer REG_SURREAL= 4;
list REG_NAMES = ["Mock-Epic", "Couplet", "Bawdy", "Mockery", "Surreal"];

/* ---------- Word banks ---------- */

/* Mock-heroic interiors */
list MH_ADJ  = ["craven","witless","graceless","sodden","puffed-up",
                "ill-favoured","blundering","mead-soaked","feckless",
                "doddering","gormless","preening","quaking","craven-hearted",
                "wine-soaked","lily-livered","bumbling","oafish","vainglorious"];
list MH_BEAST= ["cur","ass","toad","goose","weasel","newt","hog","magpie",
                "donkey","carp","stoat","jackdaw","pigeon","ferret","mule",
                "peacock","slug","gander"];
list MH_DEED = ["doth reek of week-old mead","could not best a sleeping snail",
                "trips upon his own two feet","fled the field ere swords were drawn",
                "boasts loud yet trembles louder","mistakes his shadow for a foe",
                "weeps at the clash of cutlery","calls retreat a clever tactic",
                "challenges only the unarmed and the absent",
                "faints at the smell of his own courage",
                "measures valour by the volume of his boasts",
                "guards the rear with admirable dedication"];

/* Bawdy tavern interiors */
list BW_ADJ  = ["soggy","flea-bitten","ale-soaked","gap-toothed","greasy",
                "swag-bellied","crooked-nosed","unwashed","wart-ridden",
                "pickled","beer-bellied","snaggle-toothed","lice-ridden",
                "onion-breathed","squint-eyed","scab-kneed","sour-smelling",
                "crumb-caked"];
list BW_N    = ["tankard-thief","privy-dweller","gutter-rat","barrel-bottom",
                "swill-gulper","trough-licker","bilge-sack","mud-wallower",
                "ale-hound","cesspit-paddler","floor-licker","sausage-thief",
                "stool-warmer","keg-leech","slop-bucket","ditch-sleeper",
                "crumb-snatcher","tankard-drainer"];
list BW_TAG  = ["and twice as fragrant","with breath to fell an ox",
                "that no tavern will seat","spurned by every wench in three shires",
                "and proud of neither","barred from every inn but one",
                "who lost a wrestling match to a stool",
                "last bathed when the old king reigned",
                "whom even the dogs decline to greet",
                "and the pigs filed a complaint",
                "still owing coin in four taverns"];

/* Vicious mockery (D&D cantrip flavour, short and barbed) */
list VM = ["Your sword arm shakes like a leaf in a gale.",
           "Even your reflection looks away in shame.",
           "I have met turnips with sharper wit.",
           "You fight as bravely as you bathe -- which is to say, never.",
           "A scarecrow strikes more fear, and it at least keeps the crows honest.",
           "Your ancestors weep, and frankly so do I.",
           "You could trip over a thought, if ever one arrived.",
           /* -- the perspective-redefining tier -- */
           "People do not forget you. They were never quite sure you arrived.",
           "Every room you leave breathes a small, grateful sigh.",
           "You are the silence after a joke no one understood.",
           "Your friends are simply strangers who have not yet checked the time.",
           "You are a story people start telling, then quietly decide isn't worth finishing.",
           "Somewhere, a mirror is relieved it only has to face you part of the day.",
           "You have the rare gift of being missed by no one and remembered by less.",
           "You are loved exactly as much as you suspect, and you suspect correctly.",
           "The world made room for you, then learned to need less of it.",
           "You are the moment a conversation realises it has somewhere else to be.",
           "Even your echo gives up before the sentence is done.",
           "You are proof that some absences improve a room before you have left it.",
           "People remember your name only to avoid using it.",
           "You are the warmth a fire forgets the instant you reach for it.",
           "You will be summarised, never quoted, and only once."];

/* Surreal: absurdist logic, scale gags, dream-imagery, anti-climax. */
list SUR = ["Your intellect is like a flea -- it leaps ten times its height, until you recall that height is two hundredths of an inch.",
            "You have the presence of a rumour about a draught in a room no one entered.",
            "Conversing with you is like watching a clock with no hands insist it is almost time.",
            "Your thoughts arrive single file, blindfolded, and apologising for the wrong room.",
            "You are as deep as a puddle that has heard of oceans and disapproves.",
            "Your charisma has the texture of a handshake from a glove with no one inside.",
            "You move through ideas the way a moth studies a window -- with conviction, and no progress.",
            "Somewhere a calendar lost a Tuesday, and it has been hiding inside your attention span.",
            "You are the architectural equivalent of a door painted on a wall, admired only by those in a hurry.",
            "Your wit is a firework that has read the instructions and quietly declined.",
            "You are precisely as memorable as the second sneeze.",
            "Listening to you is like being explained a colour by someone who has only smelled it.",
            "You have the depth of a footnote to a footnote that was later removed.",
            "Your opinions enter the room like furniture no one ordered."];

/* Rhyming couplets: PREFIX + interior + MID + interior + SUFFIX.
   End words of the two lines are fixed and rhyme by construction. */
list RC_ADJ = ["wretched","graceless","sodden","crooked","feeble","witless",
               "addled","dreary","lumpen","mangy","paltry","squalid","brutish","dismal"];
list RC_N   = ["dog","goat","crow","rat","toad","newt",
               "ape","hog","slug","wasp","mole","sow","gnat","cur"];

/* ---------- Targeting ---------- */
key    gTargetKey = NULL_KEY;
string gTargetName = "(no one)";
list   gAvKeys;          /* parallel lists from last scan */
list   gAvNames;

/* ---------- State ---------- */
integer gReg = 0;        /* default register: Mock-Epic */
string  gPending = "";   /* last generated line awaiting Fire */
integer gUseName = TRUE; /* address the mark by name, or fire anonymously */
integer gPage = 0;       /* current target-picker page */
integer PAGE_SIZE = 9;   /* targets per page (slots 3..11) */

/* ---------- Dialog session ---------- */
integer gChan = 0;
integer gListen = 0;
integer gMenu = 0;       /* which menu the open listen is for */
integer MENU_MAIN   = 1;
integer MENU_TARGET = 2;
integer MENU_STYLE  = 3;
integer MENU_FIRE   = 4;

/* Link-message bus to the sibling flyting-duel script in the same HUD prim.
   This script owns the touch/front door; "Duel!" hands off to the duel. */
integer BARD_BUS = 8420;

float DLG_TIMEOUT = 60.0;

/* ---------- Helpers ---------- */
string pick(list l) {
    integer n = llGetListLength(l);
    if (n <= 0) return "";
    return llList2String(l, (integer)llFrand((float)n));
}

reset_listen() {
    if (gListen) llListenRemove(gListen);
    gListen = 0;
    gMenu = 0;
    llSetTimerEvent(0.0);
}

open_dialog(integer which, string body, list buttons) {
    reset_listen();
    gChan = -1 - (integer)llFrand(1000000.0);
    gListen = llListen(gChan, "", llGetOwner(), "");
    gMenu = which;
    /* pad to multiples of 3 for cosmetic grid */
    integer n = llGetListLength(buttons);
    while ((n % 3) != 0) { buttons += " "; n += 1; }
    llSetTimerEvent(DLG_TIMEOUT);
    llDialog(llGetOwner(), body, buttons, gChan);
}

string name_btn() {
    if (gUseName) return "Name: On";
    return "Name: Off";
}

list main_buttons() {
    return ["Scan", "Style", "Insult!", name_btn(), "Duel!"];
}

show_main() {
    string addr = "by name";
    if (!gUseName) addr = "anonymous";
    string body = "The Bard's Tongue\n\n"
        + "Mark:    " + gTargetName + "\n"
        + "Style:   " + llList2String(REG_NAMES, gReg) + "\n"
        + "Address: " + addr + "\n\n"
        + "Choose your weapon.";
    open_dialog(MENU_MAIN, body, main_buttons());
}

show_style() {
    open_dialog(MENU_STYLE, "Choose a register:", REG_NAMES + ["Back"]);
}

/* ---------- Insult generation ----------
   useName TRUE  -> address the mark by name.
   useName FALSE -> the barb stands alone (registers that embed the
                    name mid-line use reworked, name-free phrasings). */
string gen_insult(integer reg, string nm, integer useName) {
    if (reg == REG_HEROIC) {
        if (useName) return "Hark! Yon " + pick(MH_ADJ) + " " + pick(MH_BEAST)
             + " " + nm + " " + pick(MH_DEED) + "!";
        return "Hark! Yon " + pick(MH_ADJ) + " " + pick(MH_BEAST)
             + " " + pick(MH_DEED) + "!";
    }
    if (reg == REG_RHYME) {
        /* rhyme locked: shame/name, plain/brain, disgrace/place */
        integer f = (integer)llFrand(3.0);
        if (f == 0) {
            if (useName) return "A " + pick(RC_ADJ) + " " + pick(RC_N) + " brings its house to shame;\n"
                 + nm + ", that beast and you share more than name.";
            return "A " + pick(RC_ADJ) + " " + pick(RC_N) + " brings its house to shame;\n"
                 + "that beast and you share more than name.";
        }
        if (f == 1) {
            if (useName) return nm + ", your " + pick(RC_ADJ) + " manner makes it plain:\n"
                 + "you bear a " + pick(RC_N) + "'s heart and half its brain.";
            return "Your " + pick(RC_ADJ) + " manner makes it plain:\n"
                 + "you bear a " + pick(RC_N) + "'s heart and half its brain.";
        }
        if (useName) return "Behold this " + pick(RC_ADJ) + " " + pick(RC_N) + ", a sore disgrace;\n"
             + "yet " + nm + " somehow stoops to take its place.";
        return "Behold this " + pick(RC_ADJ) + " " + pick(RC_N) + ", a sore disgrace;\n"
             + "yet you somehow stoop to take its place.";
    }
    if (reg == REG_BAWDY) {
        if (useName) return nm + ", you " + pick(BW_ADJ) + " " + pick(BW_N)
             + ", " + pick(BW_TAG) + "!";
        return "You " + pick(BW_ADJ) + " " + pick(BW_N) + ", " + pick(BW_TAG) + "!";
    }
    if (reg == REG_MOCK) {
        if (useName) return nm + " -- " + pick(VM);
        return pick(VM);
    }
    if (reg == REG_SURREAL) {
        if (useName) return nm + " -- " + pick(SUR);
        return pick(SUR);
    }
    if (useName) return nm + ", words fail me -- a rare mercy for you.";
    return "Words fail me -- a rare mercy, this once.";
}

generate_and_preview() {
    if (gUseName && gTargetKey == NULL_KEY) {
        open_dialog(MENU_MAIN, "Scan and choose a mark first (or fire anonymously).",
            main_buttons());
        return;
    }
    gPending = gen_insult(gReg, gTargetName, gUseName);
    open_dialog(MENU_FIRE, "Your barb:\n\n\"" + gPending + "\"\n\nLet it fly?",
        ["Fire!", "Re-roll", "Back"]);
}

fire() {
    if (gPending == "") return;
    llSay(0, gPending);
    gPending = "";
    reset_listen();
}

/* ---------- Scan / target ---------- */
do_scan() {
    gAvKeys = [];
    gAvNames = [];
    llSensor("", NULL_KEY, AGENT, 96.0, PI * 2.0);
}

/* Paginated target picker. Layout borrowed from plugin_animate:
   row0 (slots 0,1,2) = << , >> , Back ; remaining slots 3..11 hold
   names mapped top-to-bottom, left-to-right. Pages wrap around. */
show_targets(integer page) {
    integer total = llGetListLength(gAvNames);
    if (total == 0) {
        open_dialog(MENU_MAIN, "No souls within earshot to mock.", main_buttons());
        return;
    }

    integer max_page = (total - 1) / PAGE_SIZE;
    if (page < 0) page = max_page;        /* wrap back  */
    if (page > max_page) page = 0;        /* wrap forward */
    gPage = page;

    integer start_idx = page * PAGE_SIZE;
    integer end_idx = start_idx + PAGE_SIZE - 1;
    if (end_idx >= total) end_idx = total - 1;
    integer count = end_idx - start_idx + 1;

    /* Size the list to exactly nav + count, then map each name to a
       top-row-first slot so none of the placeholders survive. */
    list final_buttons = ["<<", ">>", "Back"];
    integer p;
    for (p = 0; p < count; p += 1) final_buttons += [" "];

    integer total_buttons = 3 + count;
    list slots = [];
    if (total_buttons > 9)  slots += [9];
    if (total_buttons > 10) slots += [10];
    if (total_buttons > 11) slots += [11];
    if (total_buttons > 6)  slots += [6];
    if (total_buttons > 7)  slots += [7];
    if (total_buttons > 8)  slots += [8];
    if (total_buttons > 3)  slots += [3];
    if (total_buttons > 4)  slots += [4];
    if (total_buttons > 5)  slots += [5];

    integer i;
    for (i = 0; i < count; i += 1) {
        integer slot = llList2Integer(slots, i);
        string who = llList2String(gAvNames, start_idx + i);
        final_buttons = llListReplaceList(final_buttons, [who], slot, slot);
    }

    string body = "Choose your mark:\nPage " + (string)(page + 1)
        + " of " + (string)(max_page + 1);
    open_dialog(MENU_TARGET, body, final_buttons);
}

default {
    state_entry() {
        reset_listen();
        gTargetKey = NULL_KEY;
        gTargetName = "(no one)";
    }

    attach(key id) {
        if (id == NULL_KEY) reset_listen();
    }

    touch_start(integer num) {
        if (llDetectedKey(0) != llGetOwner()) return;
        show_main();
    }

    sensor(integer num) {
        integer i = 0;
        while (i < num) {
            gAvKeys  += (string)llDetectedKey(i);
            gAvNames += llDetectedName(i);
            i += 1;
        }
        show_targets(0);
    }

    no_sensor() {
        gAvKeys = [];
        gAvNames = [];
        open_dialog(MENU_MAIN, "No souls within earshot to mock.", main_buttons());
    }

    listen(integer chan, string nm, key id, string msg) {
        if (chan != gChan) return;
        if (id != llGetOwner()) return;
        integer which = gMenu;

        if (which == MENU_MAIN) {
            if (msg == "Scan") { reset_listen(); do_scan(); return; }
            if (msg == "Style") { show_style(); return; }
            if (msg == "Insult!") { generate_and_preview(); return; }
            if (msg == "Duel!") {
                reset_listen();
                llMessageLinked(LINK_SET, BARD_BUS, "duel.start", NULL_KEY);
                return;
            }
            if (msg == "Name: On" || msg == "Name: Off") {
                gUseName = !gUseName;
                show_main();
                return;
            }
            return;
        }
        if (which == MENU_STYLE) {
            integer idx = llListFindList(REG_NAMES, [msg]);
            if (idx != -1) gReg = idx;
            show_main();
            return;
        }
        if (which == MENU_TARGET) {
            if (msg == "<<") { show_targets(gPage - 1); return; }
            if (msg == ">>") { show_targets(gPage + 1); return; }
            if (msg == "Back") { show_main(); return; }
            integer idx = llListFindList(gAvNames, [msg]);
            if (idx != -1) {
                gTargetKey = (key)llList2String(gAvKeys, idx);
                gTargetName = msg;
            }
            show_main();
            return;
        }
        if (which == MENU_FIRE) {
            if (msg == "Fire!") { fire(); return; }
            if (msg == "Re-roll") { generate_and_preview(); return; }
            if (msg == "Back") { gPending = ""; show_main(); return; }
            return;
        }
    }

    timer() {
        reset_listen();
    }
}
