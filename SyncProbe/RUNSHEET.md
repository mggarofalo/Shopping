# Sync Probe run sheet

Two people, two iPhones on two different Apple IDs, one Apple Watch. Allow about 90 minutes.

The app is called **Sync Probe**. It is a test tool, not the grocery app. Nothing you do in it touches your real list.

## Who is who

- **Phone A** is Michael's iPhone. It creates the Home and is called the *owner*.
- **Phone B** is the other iPhone, on the other Apple ID. It joins and is called the *member*.
- **The Watch** should be the one paired with Phone B. If only Phone A has a Watch, use that one and write "Watch belongs to A" on your notes; measurement 5 then tests less.

The app has three tabs: **List**, **Scenarios** and **Log**. The top of the List tab says which side the phone is: `owner (A)` or `member (B)`.

## Rules for every measurement

1. Before each measurement, on **both** phones: open the **Log** tab, type the measurement name in the Marker box (for example `M3 start`) and tap **Mark**. This is how the logs get lined up afterwards.
2. If red text appears on the List or Scenarios tab, do not dismiss it yet. Write down what you had just tapped, then tap **Dismiss error** and carry on.
3. "Go offline" means: turn on Airplane Mode **and** check that Wi-Fi is off. "Go online" means turn Airplane Mode off and wait for the Wi-Fi or mobile signal symbol.
4. "Pull to refresh" means drag the list on the List tab downward and let go.
5. Keep a sheet of paper. Each measurement below says what to write on it.

## Before you start

On both phones and the Watch: signed in to iCloud, iCloud Drive on, Sync Probe installed, both phones online. Open Sync Probe once on each.

---

## Measurement 1: invite by a texted link

Goal: how many taps it takes to join, and whether a used link works twice.

1. **Phone A:** List tab → **Create Home**. Wait until the title reads `Home · owner (A)`.
2. **Phone A:** type `Milk` in **Add item** and press Return.
3. **Phone A:** **People** → **Make a one-time link** → **Send the link** → Messages → send it to Phone B.
4. **Phone B:** open Messages and tap the link. From that tap, **count every tap** until Sync Probe shows `Home · member (B)` with Milk in the list. Count taps on system prompts too.
5. If tapping the link does not end in Sync Probe showing the Home: copy the link, open Sync Probe on Phone B, paste it into the box on the List tab and tap **Join with pasted link**. Write "needed paste".
6. **Phone A:** **People** → **Refresh people**. Leave the sheet open for ten seconds, then tap **Done**.
7. **Used link, second time.** On Phone B, go back to Messages and tap the same link again. Write down what happens (an error, nothing, the app opens).
8. **Used link, another person.** If you have a third Apple ID on any device, send it the same link and tap it there. Write down what happens. If you have none, write "no third account".

**Write down:** number of taps in step 4; what you saw in steps 5, 7 and 8.

## Measurement 2: the member reads and writes

1. **Phone B:** add an item called `Bread`.
2. **Phone B:** swipe Milk to the right and tap **+1**. Tap Milk once to put it in the cart (a cart symbol appears).
3. **Phone A:** wait up to 30 seconds without touching anything. If Bread has not appeared, pull to refresh.
4. **Phone A:** add `Eggs`. Check it appears on Phone B the same way.

**Write down:** whether Bread, Milk ×2 and the person symbol on Milk appeared on Phone A, and whether you had to pull to refresh. Same for Eggs on Phone B.

## Measurement 3: both phones offline

Five conflicts. Both phones do steps together.

1. **Phone A (online):** Scenarios tab → **Reset scenario items**.
2. **Both phones:** List tab, pull to refresh. Check that both show four items whose names start with `1 ·`, `2 ·`, `3 ·` and `4 ·`, and that neither shows `Oat milk`.
3. **Both phones:** go offline.
4. **Both phones:** Scenarios tab. Tap each of the five numbered rows once, top to bottom: **1 · Same field**, **2 · Different fields**, **3 · Edit against delete**, **4 · Purchase against quantity edit**, **5 · Same name created on both**. The grey line under each row says what that phone does.
5. **Phone A:** go online. Wait 30 seconds.
6. **Phone B:** go online. Wait 30 seconds.
7. **Both phones:** List tab, pull to refresh twice, ten seconds apart.
8. **Both phones:** Scenarios tab → **Log scenario results**.
9. **Both phones:** look at the List tab side by side.

**Write down** for each of the five items: quantity and note shown on Phone A, and on Phone B; whether item 3 exists on each phone; whether item 4 is struck through on each phone; **how many Oat milk rows each phone shows** (the hoped-for answer is one).

Then repeat steps 1 to 9 once more, but in step 5 and 6 bring **Phone B** online first. Mark it `M3 second run`.

## Measurement 4: how fast changes travel

Both phones online, Sync Probe open and in front on both, screens kept awake (tap the screen now and then).

**4a. Phone A to Phone B**

1. **Both phones:** Log tab → **Clear**, then Mark `M4a`.
2. **Phone A:** Scenarios tab → leave **Send each edit immediately** off → **Run 20 edits**. It takes one minute. Do not touch Phone B.
3. **Phone B:** Log tab. Near the top it shows `Received N timed edits · median lag X ms`.

**Write down:** N and X from Phone B.

**4b. Phone B to Phone A.** Same again the other way round: Clear and Mark `M4b` on both, **Run 20 edits** on Phone B, read N and X on Phone A.

**4c and 4d.** Repeat 4a and 4b with **Send each edit immediately** switched on. Mark them `M4c` and `M4d`.

**4e. Fetch on coming back to the front**

1. **Phone B:** press the Home gesture so Sync Probe is in the background. Lock the phone.
2. **Phone A:** add three items (any names).
3. Wait one minute.
4. **Phone B:** unlock and open Sync Probe. Go to the Log tab and find the newest line containing `foreground fetch took`.

**Write down:** the number of milliseconds on that line, and whether the three items were already in the list when the app opened.

**4f. Phone to Watch, with the Watch's phone off**

1. Turn the Watch's own iPhone **completely off** (hold the side button, slide to power off). The Watch must have Wi-Fi or its own mobile connection.
2. **Watch:** open Sync Probe. Wait for the list. Open **Log** and tap **Clear**, then go back.
3. **The other phone:** Scenarios → **Run 20 edits** (immediate send off).
4. **Watch:** keep the app in front by turning the crown now and then. Afterwards open **Log**; the top line shows `Received N · median lag X ms`.
5. **Watch:** press the crown to leave the app, wait a minute, add an item on the phone, then open Sync Probe on the Watch again. In Log, find the newest `foreground fetch took` line.
6. Turn the iPhone back on.

**Write down:** N and X from step 4; the milliseconds from step 5; whether the list on the Watch filled in at all in step 2.

## Measurement 5: does the member's Watch get the Home by itself

Do this with the Watch paired to Phone B, after Phone B joined in measurement 1.

1. **Watch:** open Sync Probe. Do not tap anything for 30 seconds.
2. If the items appear: write "appeared by itself after N seconds".
3. If it says **No Home yet**: tap **Look for a Home** and wait 30 seconds. Write what happens.
4. **Watch:** tap an item to put it in the cart. Check the person symbol appears on that item on Phone A.

**Write down:** steps 2 or 3, and whether the cart tap reached Phone A.

## Measurement 6: leave and remove

**6a. The member leaves**

1. **Both phones:** Mark `M6a`.
2. **Phone B:** People → **Leave this Home**. Tap **Done**.
3. **Phone B:** wait 30 seconds, pull to refresh, and look at the List tab.
4. **Phone B:** try to add an item called `After leaving`.
5. **Phone A:** People → **Refresh people**. Then check the list.

**Write down:** what Phone B's List tab shows after leaving (still the items, or "No Home"); whether `After leaving` shows on Phone A; whether Phone A's list changed at all.

**6b. The owner removes the member**

1. Join again: repeat measurement 1 steps 3 to 6 with a **new** link.
2. **Both phones:** Mark `M6b`.
3. **Phone A:** People → **Refresh people** → find the row that is not the owner → **Remove this person** → **Done**.
4. **Phone B:** do nothing for one minute and watch the list. Then pull to refresh.
5. **Phone B:** try to add an item called `After removal`.

**Write down:** whether Phone B's list emptied by itself, after a pull, or not at all; any red error text; whether `After removal` reached Phone A.

Join once more with a new link before measurement 7 so both phones are in the Home again.

## Measurement 7: cold launch with 500 items

1. **Phone A:** Scenarios → **Seed 500 items**. Wait two minutes with the app open.
2. **Phone B:** pull to refresh until the List tab header says 500 or more items. Write down roughly how long that took.
3. **Both phones:** close Sync Probe completely (swipe up from the bottom, pause, flick the Sync Probe card away).
4. **Both phones:** wait ten seconds, then open Sync Probe.
5. **Both phones:** Log tab → find the newest line starting `COLD LAUNCH to rows`.
6. Repeat steps 3 to 5 two more times.

**Write down:** the three millisecond numbers for each phone, and how long step 2 took.

When finished, **Phone A:** Scenarios → **Delete seed items**.

---

## Sending the results back

1. **Each phone:** Log tab → **Share log** (top right) → AirDrop it to the Mac mini, or **Save to Files** in iCloud Drive. Rename them `phone-A-log.txt` and `phone-B-log.txt`.
2. **Watch:** Log → **Share log** → Messages → send to Michael. If that does not work, a photo of the Watch's Log screen showing the `Received … median lag` line is enough.
3. Photograph your sheet of notes.
4. Tell Claude where the three files and the photo are.

Do not clear the Log between the last measurement and sharing it. The **Clear** steps in measurement 4 are fine because those numbers are on your sheet.

## If something goes wrong

- **The app shows "Not Authenticated" in red:** the phone is not signed in to iCloud, or iCloud Drive is off. Fix that in Settings and reopen the app.
- **A phone is stuck in the wrong state:** People → **Forget this device's copy**, then List → **Look for a Home on this iCloud account**.
- **Start completely over:** Phone B → People → Leave this Home. Phone A → People → **Delete the Home from iCloud**. Then begin again at measurement 1.
