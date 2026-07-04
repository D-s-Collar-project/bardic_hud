/* =============================================================
   bardic_flyting_content.lsl  --  "The Bard's Tongue: Content"
   Loads the flyting word banks from a notecard into memory once
   (at attach / on edit), then serves finished lines to the duel
   engine over the link bus. Keeps the heavy, oft-edited content
   out of the engine's 64 KB and editable in-world.

   REVISION: 2
   CHANGES:
     r2 - A tongue-tied (missing notecard) is a forfeit, and now savaged
          twice: the "lost the pages" line plus "Furthermore, and most
          grievously, ..." + a burn from the baked FORFEIT bank. The bank
          is baked (not in the notecard), since the missing notecard can't
          supply its own funeral.
     r1 - Initial: notecard loader + content server (cget/cput).
   NOTECARD: "flyting_content"  (see that file for the format)

   LINK BUS (BARD_BUS):
     in   cget|round              -> a class, a setup, and 3 options
     in   cget|setup              -> a class + a setup (PvP setter)
     in   cget|options|<class>    -> 3 options for that class (PvP responder)
     out  cput|round|<class>|<setup>|<good>|<offm>|<offr>
     out  cput|setup|<class>|<setup>
     out  cput|options|<good>|<offm>|<offr>
     out  cput|fail               -> no content; the bard is tongue-tied

   If the notecard is missing/empty, any request says, to the crowd:
     "Alack, yon bard hath lost the pages of their performance
      and is tongue-tied!"
   ============================================================= */

string  NOTECARD = "flyting_content";
integer BARD_BUS = 8420;

/* Forfeit burns -- spoken when the bard is tongue-tied (no notecard). These
   MUST be baked here, since the very content that's missing can't supply
   them. A tongue-tied is a forfeit, and a forfeit is savaged. Each line
   completes "Furthermore, and most grievously, ..." */
list FORFEIT = [
    "the forfeit stands, the crowd disperses, and not one soul will recall you were here.",
    "a contest fled is a contest lost, and a bard struck dumb is no bard at all.",
    "the lute is seized, the stage is swept, and your name is struck from the bill.",
    "history will note only that you came, you gaped, and you were led gently away.",
    "even the hecklers have gone home, finding nothing here worth the heckling.",
    "the silence you leave behind is the finest verse you have ever composed.",
    "a tongue that cannot answer is one best kept behind the teeth, forever.",
    "the judges award this bout to anyone at all -- anyone -- who is not you."];

/* ---------- load state ---------- */
integer gReady;
integer gLine;
key     gQuery;
integer gCur;        /* index of the class currently being parsed (-1 = none) */

/* ---------- banks (parallel lists, keyed by class index) ---------- */
list gClasses;       /* class rhyme names, e.g. "ame"     */
list gSetC; list gSetT;     /* setups:  class-index, text */
list gGoodC; list gGoodT;   /* goods                      */
list gOffmC; list gOffmT;   /* off-meter decoys           */
list gOffr;                 /* off-rhyme decoys (shared)  */

/* ---------- helpers ---------- */
integer rnd(integer n) {
    if (n <= 0) return 0;
    return (integer)llFrand((float)n);
}
string pickL(list l) {
    integer n = llGetListLength(l);
    if (n <= 0) return "";
    return llList2String(l, rnd(n));
}
/* random text whose parallel class-index equals ci */
string pickClass(list cls, list txt, integer ci) {
    list m = [];
    integer i;
    integer n = llGetListLength(cls);
    for (i = 0; i < n; i += 1) {
        if (llList2Integer(cls, i) == ci) m += [llList2String(txt, i)];
    }
    return pickL(m);
}
tongue_tied() {
    llSay(0, "Alack, yon bard hath lost the pages of their performance and is tongue-tied!");
    llSay(0, "Furthermore, and most grievously, " + pickL(FORFEIT));
}

parse_line(string line) {
    line = llStringTrim(line, STRING_TRIM);
    if (line == "") return;
    if (llGetSubString(line, 0, 0) == "#") return;
    integer sep = llSubStringIndex(line, "|");
    if (sep == -1) return;
    string tag = llGetSubString(line, 0, sep - 1);
    string txt = llGetSubString(line, sep + 1, -1);

    if (tag == "class") { gClasses += [txt]; gCur = llGetListLength(gClasses) - 1; return; }
    if (tag == "offr")  { gOffr += [txt]; return; }
    if (gCur < 0) return;                       /* setup/good/offm need a class first */
    if (tag == "setup") { gSetC += [gCur]; gSetT += [txt]; return; }
    if (tag == "good")  { gGoodC += [gCur]; gGoodT += [txt]; return; }
    if (tag == "offm")  { gOffmC += [gCur]; gOffmT += [txt]; return; }
}

load() {
    gReady = FALSE; gLine = 0; gCur = -1;
    gClasses = []; gSetC = []; gSetT = []; gGoodC = []; gGoodT = [];
    gOffmC = []; gOffmT = []; gOffr = [];
    if (llGetInventoryType(NOTECARD) != INVENTORY_NOTECARD) return;  /* missing -> stays not-ready */
    gQuery = llGetNotecardLine(NOTECARD, 0);
}

reply(string s) { llMessageLinked(LINK_SET, BARD_BUS, s, NULL_KEY); }

/* ---------- events ---------- */
default {
    state_entry() { load(); }
    on_rez(integer sp) { llResetScript(); }
    attach(key id) { if (id != NULL_KEY) llResetScript(); }
    changed(integer c) { if (c & CHANGED_INVENTORY) llResetScript(); }  /* notecard edited -> reload */

    dataserver(key q, string data) {
        if (q != gQuery) return;
        if (data == EOF) { gReady = TRUE; return; }
        parse_line(data);
        gLine += 1;
        gQuery = llGetNotecardLine(NOTECARD, gLine);
    }

    link_message(integer s, integer num, string msg, key id) {
        if (num != BARD_BUS) return;
        list p = llParseString2List(msg, ["|"], []);
        if (llList2String(p, 0) != "cget") return;
        string what = llList2String(p, 1);

        integer nc = llGetListLength(gClasses);
        if (!gReady || nc == 0) {           /* no pages -> tongue-tied */
            tongue_tied();
            reply("cput|fail");
            return;
        }

        if (what == "round") {
            integer ci = rnd(nc);
            reply("cput|round|" + llList2String(gClasses, ci)
                + "|" + pickClass(gSetC, gSetT, ci)
                + "|" + pickClass(gGoodC, gGoodT, ci)
                + "|" + pickClass(gOffmC, gOffmT, ci)
                + "|" + pickL(gOffr));
            return;
        }
        if (what == "setup") {
            integer ci = rnd(nc);
            reply("cput|setup|" + llList2String(gClasses, ci)
                + "|" + pickClass(gSetC, gSetT, ci));
            return;
        }
        if (what == "options") {
            integer ci = llListFindList(gClasses, [llList2String(p, 2)]);
            if (ci == -1) { reply("cput|fail"); return; }
            reply("cput|options|" + pickClass(gGoodC, gGoodT, ci)
                + "|" + pickClass(gOffmC, gOffmT, ci)
                + "|" + pickL(gOffr));
            return;
        }
    }
}
