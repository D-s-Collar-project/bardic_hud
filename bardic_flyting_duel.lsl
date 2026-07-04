/* =============================================================
   bardic_flyting_duel.lsl  --  "The Bard's Tongue: Flyting Duel"
   Solo v1 (you vs the HUD-bard), in the Assassin's Creed Valhalla
   manner: the bard lands a line; you pick, within 15 seconds, the
   one retort of three that RHYMES *and* SCANS *and* burns. Rhyme-
   only or off-rhyme = you stumbled (lose a bar). Silence = you dried
   up (instant loss, and the crowd savages you).

   REVISION: 3
   CHANGES:
     r3 - Menu gains "Challenge": hands off to bardic_flyting_comms.lsl
          (link msg "comms.find") to discover a nearby bard and run the
          challenge handshake. New "pvp.begin|<opp>|<role>|<mode>" handler
          receives the agreed match from comms (announce-only for now; the
          turn-by-turn PvP exchange is the next step).
     r2 - Entry is now via link_message ("duel.start" on BARD_BUS) from the
          insult-HUD shell, which owns the touch. Removed our own
          touch_start so one touch on the shared prim opens one menu.
   DESIGN (settled with the bard-keeper):
     - 15s per pick; the clock RUNS during "Again" (quick-witted or dead).
     - Each pick:  rhyme+meter+burn -> you land it (bard loses a bar)
                   rhyme-only / off-rhyme -> you stumble (you lose a bar)
                   no answer (15s) -> FUMBLE: sudden-death loss, savaged.
     - Outcome by composure margin (yours - bard's) at the end:
                   >=3 decisive win  (you TAUNT the loser)
                   ==2 win           (loser ACKNOWLEDGES you, no taunt)
                   <=1 / level draw   (honours even)
                   < 0  loss          (you are TAUNTED)
                   fumble             loss + SAVAGE taunt
     - Modes:  DUEL = capped at ROUND_CAP rounds, then tally.
               DEATHMATCH = no cap; runs till a break, a fumble, or a yield.
   NOTE: meter is carried by AUTHORING (the GOOD line scans with the
     setup; the off-meter decoy clunks). Two rhyme classes seeded here;
     the banks are built to grow.
   ============================================================= */

/* ---------- tuning ---------- */
float   PICK_TIME   = 15.0;   /* seconds to answer before a fumble  */
integer START_COMP  = 3;      /* composure bars, each side          */
integer ROUND_CAP   = 5;      /* DUEL mode: rounds before the tally */

/* link-message bus from the insult-HUD shell (same prim). The shell owns
   the touch; we wake on "duel.start". */
integer BARD_BUS    = 8420;

/* ---------- modes ---------- */
integer MODE_DUEL  = 0;
integer MODE_DEATH = 1;

/* ---------- pick grades ---------- */
integer G_GOOD  = 0;   /* rhyme + meter + burn -> the win   */
integer G_METER = 1;   /* rhymes, breaks the rhythm -> weak */
integer G_RHYME = 2;   /* good burn, no rhyme -> weak       */

/* ---------- resolution causes ---------- */
integer R_TALLY  = 0;
integer R_FUMBLE = 1;
integer R_YIELD  = 2;

/* =============================================================
   CONTENT
   Each rhyme class: SETUP lines (the bard's taunt, ending on the
   class rhyme, ~iambic pentameter) + GOOD ripostes (same rhyme, same
   scan) + OFFM ripostes (same rhyme, broken rhythm). OFFR (off-rhyme
   but cutting) is shared across classes.
   ============================================================= */

/* ---- class A : "-ame" ---- */
list SET_A = [
    "You strut and crow as though you'd earned a name,",
    "Each boast you bray brings your own house to shame,",
    "Thy verse limps in, then leaves the hall the same,"];
list GOOD_A = [
    "yet every hound out-sings your sorry game.",
    "but time will yawn and soon forget your name.",
    "a guttering wick out-glows your feeble flame.",
    "and twice as dull, and only half as tame."];
list OFFM_A = [        /* rhymes on -ame, but the rhythm trips */
    "and honestly your whole face is a shame.",
    "well, you're the one who's also just the same.",
    "yeah, and your mother, she is too to blame."];

/* ---- class B : "-ain" ---- */
list SET_B = [
    "You pour out words like rain that floods the plain,",
    "You flaunt your wit and strut it down the lane,",
    "You claim a poet's heart, a scholar's brain,"];
list GOOD_B = [
    "yet not one drop of sense survives the strain.",
    "and lose it somewhere south of your own brain.",
    "a leaking pail holds more than your spare brain.",
    "you'd labour, friend, to organise a stain."];
list OFFM_B = [
    "and that is, honestly, a bit of a pain.",
    "but you are also kind of really vain.",
    "well anyway you also have no brain."];

/* ---- shared off-rhyme burns (cutting, but break the couplet) ---- */
list OFFR = [
    "and yet your wit still trips over its feet.",
    "the crows compose a defter verse than you.",
    "a turnip keeps a sharper point than this.",
    "go home; the silence misses you the most.",
    "your cleverest thought died hunting for the door.",
    "even your echo left to find a friend.",
    "a scarecrow holds the field with twice your nerve.",
    "I've heard a kettle make a finer point."];

/* ---------- generator banks ---------- */
list BARD_NAMES = ["Mad Aengus","Old Crow","Sour Tam","Black-Tongue Hugh",
                   "Grizzled Bess","the Tatterdemalion","Crookback Mungo"];

/* fumble (you dried up) -- savage, third person */
list FUM_STATE   = ["dumbstruck","routed","unmanned","addled","flummoxed",
                    "struck witless","set reeling","left agape"];
list FUM_QUALITY = ["savagery","venom","barbed tongue","merciless rhyme",
                    "withering scorn","needle-sharp wit"];
list FUM_FACULTY = ["tongue","wit","nerve","courage","every readied word"];
list FUM_ACTION  = ["fumbled","curdled","fled outright","withered",
                    "turned to porridge","tied itself in knots","took to its heels"];
list FUM_SIMILE  = ["a pig wallowing in a trough",
                    "a drunkard reaching for a door that isn't there",
                    "a goat that forgot the trick of chewing",
                    "a hen that misremembered how to cluck",
                    "a fish discovering the concept of land",
                    "a minstrel with no strings and no shame"];

/* victory taunt (decisive) -- complete barbs */
list TAUNT = ["Crawl home; even thy shadow seeks better company.",
              "Thou wert out-rhymed, out-witted, and out-stayed -- yield the field.",
              "Take thy slack jaw and thy redder face, and go.",
              "The crows kept better time than thee; away.",
              "Thy tongue is hereby retired, with neither honour nor pension."];

/* gracious acknowledgment (a 2-bar loss, bested by a better line) */
list ACK = ["Well flyted -- the sharper tongue is thine this day.",
            "I yield, and gladly; thou hast the better of it.",
            "Aye, that one landed. The crown is thine.",
            "Bested, fair and square -- I'll drink to thy wit."];

/* ---------- state ---------- */
integer gMode;
integer gYou;        /* your composure  */
integer gBard;       /* bard's composure */
integer gRound;
string  gBardName;

string  gSetup;      /* current bard line */
list    gOpts;       /* stride 2: [grade, line, grade, line, grade, line] */

integer gChan;
integer gListen;
integer gInRound;    /* TRUE while a pick is pending */

/* ---------- helpers ---------- */
string pick(list l) {
    integer n = llGetListLength(l);
    if (n <= 0) return "";
    return llList2String(l, (integer)llFrand((float)n));
}

string me()   { return llKey2Name(llGetOwner()); }

string bars(integer n) {
    string s = "";
    integer i = 0;
    while (i < START_COMP) {
        if (i < n) s += "@";
        else       s += ".";
        i += 1;
    }
    return s;
}

reset_listen() {
    if (gListen) llListenRemove(gListen);
    gListen = 0;
    llSetTimerEvent(0.0);
}

/* ---------- generators ---------- */
string gen_fumble(string L, string W) {
    integer t = (integer)llFrand(3.0);
    if (t == 0)
        return L + " was so " + pick(FUM_STATE) + " by " + W + "'s " + pick(FUM_QUALITY)
             + " that their " + pick(FUM_FACULTY) + " " + pick(FUM_ACTION)
             + " like " + pick(FUM_SIMILE) + "!";
    if (t == 1)
        return W + "'s " + pick(FUM_QUALITY) + " left " + L + " so " + pick(FUM_STATE)
             + " their tongue " + pick(FUM_ACTION) + " like " + pick(FUM_SIMILE) + ".";
    return L + " reached for a retort and came back with naught but air and shame -- "
         + "the crowd has heard funnier graves.";
}

string gen_taunt(string W, string L) {
    return W + " takes the laurel: \"" + L + ", " + pick(TAUNT) + "\"";
}

string gen_ack(string L, string W) {
    return L + " bows to " + W + ": \"" + pick(ACK) + "\"";
}

string gen_draw(string A, string B) {
    return "Honours even -- " + A + " and " + B
         + " part with tongues unbroken and the crowd undecided.";
}

/* ---------- dialog ---------- */
/* Re-issues the round dialog on the CURRENT channel. Touches neither the
   listen nor the timer, so "Again" repeats the line with the 15s clock
   still running. */
render_round() {
    string body = gBardName + " flytes you   (round " + (string)gRound + ")\n"
        + "Your nerve  [" + bars(gYou)  + "]\n"
        + gBardName + "  [" + bars(gBard) + "]\n\n"
        + "\"" + gSetup + "\"\n\n"
        + "Answer (rhyme AND rhythm both, to land it):\n"
        + "1. " + llList2String(gOpts, 1) + "\n"
        + "2. " + llList2String(gOpts, 3) + "\n"
        + "3. " + llList2String(gOpts, 5);

    llDialog(llGetOwner(), body, ["1","2","3","Again","Yield"," "], gChan);
}

begin_round() {
    gRound += 1;

    /* choose a rhyme class, a setup, and the three graded retorts */
    string setup; string good; string offm;
    if (llFrand(2.0) < 1.0) {
        setup = pick(SET_A); good = pick(GOOD_A); offm = pick(OFFM_A);
    } else {
        setup = pick(SET_B); good = pick(GOOD_B); offm = pick(OFFM_B);
    }
    gSetup = setup;

    gOpts = [G_GOOD, good, G_METER, offm, G_RHYME, pick(OFFR)];
    gOpts = llListRandomize(gOpts, 2);   /* shuffle the three slots */

    /* the bard speaks, for the crowd */
    llSay(0, gBardName + ": \"" + gSetup + "\"");

    /* fresh listen channel for this round; then arm the 15s clock */
    if (gListen) llListenRemove(gListen);
    gChan = -1 - (integer)llFrand(1000000.0);
    gListen = llListen(gChan, "", llGetOwner(), "");
    gInRound = TRUE;
    render_round();
    llSetTimerEvent(PICK_TIME);           /* arm the clock for this round */
}

resolve(integer cause) {
    reset_listen();
    gInRound = FALSE;
    string you = me();

    if (cause == R_FUMBLE) {
        llSay(0, gen_fumble(you, gBardName));
        return;
    }
    if (cause == R_YIELD) {
        llSay(0, you + " yields the field to " + gBardName + ".");
        llSay(0, gen_ack(you, gBardName));   /* a yielded match: bow out with honour */
        return;
    }

    /* tally by margin (yours - bard's) */
    integer m = gYou - gBard;
    if (m >= 3)      llSay(0, gen_taunt(you, gBardName));      /* decisive: you taunt   */
    else if (m == 2) llSay(0, gen_ack(gBardName, you));        /* win: bard acknowledges */
    else if (m >= 0) llSay(0, gen_draw(you, gBardName));       /* +1 / level: draw       */
    else             llSay(0, gen_taunt(gBardName, you));      /* you trail: you taunted */
}

/* end-of-round bookkeeping: end early on a break, else continue/cap */
after_pick() {
    if (gYou <= 0)  { resolve(R_TALLY); return; }   /* you broke -> trailing loss */
    if (gBard <= 0) { resolve(R_TALLY); return; }   /* you broke them -> win       */
    if (gMode == MODE_DUEL && gRound >= ROUND_CAP) { resolve(R_TALLY); return; }
    begin_round();
}

start_duel(integer mode) {
    gMode = mode;
    gYou = START_COMP;
    gBard = START_COMP;
    gRound = 0;
    gBardName = pick(BARD_NAMES);
    string modeName = "Duel";
    if (mode == MODE_DEATH) modeName = "Deathmatch";
    llSay(0, "A flyting " + modeName + " begins: " + me() + " against " + gBardName + ". Let tongues be whetted!");
    begin_round();
}

show_menu() {
    reset_listen();
    gChan = -1 - (integer)llFrand(1000000.0);
    gListen = llListen(gChan, "", llGetOwner(), "");
    gInRound = FALSE;
    llDialog(llGetOwner(),
        "The Bard's Tongue -- Flyting Duel\n\n"
        + "DUEL / DEATHMATCH: practise solo against the house bard.\n"
        + "CHALLENGE: find a real bard nearby and call them out.\n\n"
        + "Answer each line within " + (string)((integer)PICK_TIME) + "s, or dry up and be savaged.",
        ["Duel","Deathmatch","Challenge","Close"], gChan);
}

/* ---------- events ---------- */
default {
    state_entry() { reset_listen(); }

    attach(key id) { if (id == NULL_KEY) reset_listen(); }

    /* No touch of our own — the insult-HUD shell owns the front door and
       hands us control here. */
    link_message(integer sender, integer num, string msg, key id) {
        if (num != BARD_BUS) return;
        if (msg == "duel.start") { show_menu(); return; }

        /* A challenge was agreed by both sides; bardic_flyting_comms.lsl hands
           us the confirmed match. The turn-by-turn PvP exchange is the next
           build step -- for now we announce the bout so the handshake is
           visible end to end. */
        if (llSubStringIndex(msg, "pvp.begin|") == 0) {
            list p = llParseString2List(msg, ["|"], []);
            key opp = (key)llList2String(p, 1);
            integer mode = (integer)llList2String(p, 3);
            string mname = "Duel";
            if (mode == MODE_DEATH) mname = "Deathmatch";
            llSay(0, "A flyting " + mname + " is set: " + me() + " vs "
                + llKey2Name(opp) + ". (PvP exchange coming next.)");
            return;
        }
    }

    listen(integer chan, string nm, key id, string msg) {
        if (chan != gChan || id != llGetOwner()) return;

        if (!gInRound) {                       /* main menu */
            if (msg == "Duel")       start_duel(MODE_DUEL);
            else if (msg == "Deathmatch") start_duel(MODE_DEATH);
            else if (msg == "Challenge") {     /* hand off to the comms script */
                reset_listen();
                llMessageLinked(LINK_SET, BARD_BUS, "comms.find", NULL_KEY);
            }
            else reset_listen();               /* Close */
            return;
        }

        /* in a round */
        if (msg == "Yield") { resolve(R_YIELD); return; }
        if (msg == "Again") { render_round(); return; }       /* clock keeps running */

        integer slot = -1;
        if (msg == "1") slot = 0;
        else if (msg == "2") slot = 1;
        else if (msg == "3") slot = 2;
        if (slot == -1) { render_round(); return; }

        integer grade = llList2Integer(gOpts, slot * 2);
        string  line  = llList2String(gOpts,  slot * 2 + 1);

        /* you speak your chosen retort, for the crowd */
        llSay(0, me() + ": \"" + line + "\"");

        if (grade == G_GOOD) gBard -= 1;       /* landed -> bard loses a bar */
        else                 gYou  -= 1;       /* stumbled -> you lose a bar */

        gInRound = FALSE;
        after_pick();
    }

    timer() {
        if (gInRound) { resolve(R_FUMBLE); return; }   /* dried up */
        reset_listen();
    }
}
