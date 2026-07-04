/* =============================================================
   bardic_flyting_comms.lsl  --  "The Bard's Tongue: Comms"
   Discovery + challenge handshake for PvP flyting. Finds other
   bards nearby (region ping/pong), shows a picker, issues and
   receives challenges. When a challenge is accepted by both sides,
   it hands the confirmed match to the duel engine (link bus) to
   run. The actual turn-by-turn PvP exchange lives in the engine;
   this script only does the wire.

   REVISION: 2
   CHANGES:
     r2 - Refusing a challenge now earns a public burn: an explicit Decline
          makes the refuser's own HUD flyte them to the crowd (REFUSE bank).
          Auto-declines when already busy use a new BUSY verb instead of DEC,
          so the occupied are spared the burn (busy != coward).
     r1 - Initial: discovery ping/pong picker + challenge handshake.
   ARCHITECTURE: one of three scripts in the HUD prim --
     bardic_insult_hud.lsl   (shell: owns touch + insult registers)
     bardic_flyting_duel.lsl (engine: the game)
     bardic_flyting_comms.lsl (this: discovery + challenge wire)
   They talk over BARD_BUS (link_message) inside the prim, and to
   OTHER avatars' HUDs over BARD_CHAN (region chat).

   WIRE (BARD_CHAN, pipe-delimited):
     PING|<key>            "any bards out there?"  (broadcast)
     PONG|<key>            "aye, here" (to the pinger)
     CHAL|<key>|<mode>     "I challenge thee" (to one avatar)
     ACC|<key>|<mode>      "challenge accepted"
     DEC|<key>             "challenge declined" (refuser is publicly burned)
     BUSY|<key>            "already dueling" (auto-decline, no burn)
   ============================================================= */

integer BARD_CHAN = -918273645;  /* shared discovery/challenge channel, all bardic HUDs */
integer BARD_BUS  = 8420;        /* link bus to sibling scripts in this prim */

float   FIND_WINDOW = 3.0;       /* seconds to gather pongs */

/* ---------- dialog menus ---------- */
integer MENU_PICK   = 1;   /* choose an opponent  */
integer MENU_MODE   = 2;   /* Duel or Deathmatch  */
integer MENU_INVITE = 3;   /* accept/decline an incoming challenge */

/* Refusing a flyting is cowardice, and cowardice is flyted. These are
   predicates -- the refuser's name is prepended -- spoken to the crowd. */
list REFUSE = [
    "turns tail rather than trade a single verse -- the crowd will remember that silence longer than any rhyme.",
    "hasn't the nerve to answer; somewhere a sheep bleats a braver retort.",
    "refuses the flyting, and a fled contest is a coward's only confession.",
    "slinks off with tongue between legs, the challenge unanswered like every promise ever made.",
    "declines -- mark it well, good folk: big of talk, and bigger of bolt.",
    "would sooner swallow that tongue than risk using it, and we are all the poorer for never hearing it.",
    "backs away, proving the safest wit is the one never spoken -- and the dullest, too.",
    "flees the field of words; a pity, for the field stood so in need of a fool."];

/* ---------- state ---------- */
integer gPub;            /* persistent BARD_CHAN listen */
integer gDlgChan;
integer gDlgListen;
integer gMenu;

integer gFinding;        /* TRUE while gathering pongs */
list    gCandidates;     /* avatar keys that ponged */

key     gTarget    = NULL_KEY;   /* who we are challenging (outgoing) */
key     gChallenger= NULL_KEY;   /* who is challenging us (incoming)  */
integer gChalMode;               /* mode of the incoming challenge    */

/* ---------- helpers ---------- */
string pick(list l) {
    integer n = llGetListLength(l);
    if (n <= 0) return "";
    return llList2String(l, (integer)llFrand((float)n));
}

open_dlg(integer which, string body, list buttons) {
    if (gDlgListen) llListenRemove(gDlgListen);
    gDlgChan = -1 - (integer)llFrand(1000000.0);
    gDlgListen = llListen(gDlgChan, "", llGetOwner(), "");
    gMenu = which;
    integer n = llGetListLength(buttons);
    while ((n % 3) != 0) { buttons += " "; n += 1; }
    llDialog(llGetOwner(), body, buttons, gDlgChan);
}

close_dlg() {
    if (gDlgListen) llListenRemove(gDlgListen);
    gDlgListen = 0;
    gMenu = 0;
}

string mode_name(integer m) {
    if (m == 1) return "Deathmatch";
    return "Duel";
}

/* ---------- discovery ---------- */
start_find() {
    gCandidates = [];
    gFinding = TRUE;
    llOwnerSay("Casting about for bards within earshot...");
    llRegionSay(BARD_CHAN, "PING|" + (string)llGetOwner());
    llSetTimerEvent(FIND_WINDOW);
}

show_picker() {
    integer n = llGetListLength(gCandidates);
    if (n == 0) {
        llOwnerSay("No other bards answer the call. (They need this HUD too.)");
        return;
    }
    list names = [];
    integer i = 0;
    while (i < n && i < 11) {            /* leave room; 11 names + nothing else */
        names += [llKey2Name(llList2Key(gCandidates, i))];
        i += 1;
    }
    open_dlg(MENU_PICK, "Choose a bard to challenge:", names);
}

/* ---------- challenge (outgoing) ---------- */
send_challenge(integer mode) {
    if (gTarget == NULL_KEY) return;
    llRegionSayTo(gTarget, BARD_CHAN, "CHAL|" + (string)llGetOwner() + "|" + (string)mode);
    llOwnerSay("You fling a " + mode_name(mode) + " challenge at " + llKey2Name(gTarget)
        + ". Awaiting their nerve...");
}

/* ---------- challenge (incoming) ---------- */
show_invite() {
    open_dlg(MENU_INVITE,
        llKey2Name(gChallenger) + " challenges you to a flyting "
        + mode_name(gChalMode) + "!\n\nDo you take up the tongue?",
        ["Accept", "Decline"]);
}

/* ---------- handoff to the duel engine ---------- */
begin_pvp(key opponent, string role, integer mode) {
    llMessageLinked(LINK_SET, BARD_BUS,
        "pvp.begin|" + (string)opponent + "|" + role + "|" + (string)mode, NULL_KEY);
    gTarget = NULL_KEY;
    gChallenger = NULL_KEY;
    close_dlg();
}

/* ---------- wire handling (BARD_CHAN) ---------- */
handle_wire(string m) {
    list p = llParseString2List(m, ["|"], []);
    string verb = llList2String(p, 0);
    key me = llGetOwner();

    if (verb == "PING") {
        key k = (key)llList2String(p, 1);
        if (k != me) llRegionSayTo(k, BARD_CHAN, "PONG|" + (string)me);
        return;
    }
    if (verb == "PONG") {
        if (!gFinding) return;
        key k = (key)llList2String(p, 1);
        if (k == me) return;
        if (llListFindList(gCandidates, [(string)k]) == -1) gCandidates += [k];
        return;
    }
    if (verb == "CHAL") {
        key k = (key)llList2String(p, 1);
        if (k == me) return;
        /* busy (mid-handshake or already dueling) -> BUSY, NOT a refusal.
           Being occupied is not cowardice and earns no burn. */
        if (gChallenger != NULL_KEY || gTarget != NULL_KEY) {
            llRegionSayTo(k, BARD_CHAN, "BUSY|" + (string)me);
            return;
        }
        gChallenger = k;
        gChalMode = (integer)llList2String(p, 2);
        show_invite();
        return;
    }
    if (verb == "ACC") {
        key k = (key)llList2String(p, 1);
        if (k != gTarget) return;
        llOwnerSay(llKey2Name(k) + " takes up the tongue! The duel is set.");
        begin_pvp(k, "challenger", (integer)llList2String(p, 2));
        return;
    }
    if (verb == "DEC") {
        key k = (key)llList2String(p, 1);
        if (k != gTarget) return;
        llOwnerSay(llKey2Name(k) + " refused -- and the crowd is making them rue it.");
        gTarget = NULL_KEY;
        return;
    }
    if (verb == "BUSY") {
        key k = (key)llList2String(p, 1);
        if (k != gTarget) return;
        llOwnerSay(llKey2Name(k) + " is already locked in a flyting. Try again when they're free.");
        gTarget = NULL_KEY;
        return;
    }
}

/* ---------- dialog handling ---------- */
handle_dialog(string msg) {
    if (gMenu == MENU_PICK) {
        integer i = 0;
        integer n = llGetListLength(gCandidates);
        while (i < n) {
            if (llKey2Name(llList2Key(gCandidates, i)) == msg) {
                gTarget = llList2Key(gCandidates, i);
                open_dlg(MENU_MODE, "Challenge " + msg + " to which contest?",
                    ["Duel", "Deathmatch"]);
                return;
            }
            i += 1;
        }
        close_dlg();
        return;
    }
    if (gMenu == MENU_MODE) {
        integer mode = 0;
        if (msg == "Deathmatch") mode = 1;
        close_dlg();
        send_challenge(mode);
        return;
    }
    if (gMenu == MENU_INVITE) {
        if (msg == "Accept") {
            llRegionSayTo(gChallenger, BARD_CHAN,
                "ACC|" + (string)llGetOwner() + "|" + (string)gChalMode);
            llOwnerSay("You accept " + llKey2Name(gChallenger) + "'s challenge. To arms -- to tongues!");
            begin_pvp(gChallenger, "responder", gChalMode);
        } else {
            llRegionSayTo(gChallenger, BARD_CHAN, "DEC|" + (string)llGetOwner());
            /* Refusing is cowardice; the crowd around you savages you for it. */
            llSay(0, llKey2Name(llGetOwner()) + " " + pick(REFUSE));
            gChallenger = NULL_KEY;
            close_dlg();
        }
        return;
    }
}

/* ---------- events ---------- */
default {
    state_entry() {
        if (gPub) llListenRemove(gPub);
        gPub = llListen(BARD_CHAN, "", NULL_KEY, "");  /* always hear pings + challenges */
        gFinding = FALSE;
        close_dlg();
        gTarget = NULL_KEY;
        gChallenger = NULL_KEY;
    }

    attach(key id) {
        if (id != NULL_KEY) llResetScript();   /* re-arm the discovery listen on (re)attach */
    }

    link_message(integer sender, integer num, string msg, key id) {
        if (num != BARD_BUS) return;
        if (msg == "comms.find") start_find();
    }

    listen(integer chan, string nm, key id, string msg) {
        if (chan == BARD_CHAN) { handle_wire(msg); return; }
        if (chan == gDlgChan && id == llGetOwner()) { handle_dialog(msg); return; }
    }

    timer() {
        llSetTimerEvent(0.0);
        if (gFinding) {
            gFinding = FALSE;
            show_picker();
        }
    }
}
