# Phone checklist for TestFlight testers

The owner has no iPhone, so these checks are done by TestFlight testers during the M3 test. Each
check takes a few minutes. Pick one or two; you don't need to do them all.

Use a made-up name for the person you add (for example "Mama"), not a real one, so screenshots
you send contain nothing private.

For each check, send back: pass or fail, your iPhone model, its iOS version, and a screenshot when
something looks wrong.

## 1. First place in 30 seconds (REQ-PLC-001)

1. Delete the app if it is installed, then install it again from TestFlight.
2. Start a timer when you tap the app icon.
3. Add a person and choose their city.
4. Stop the timer when their sky is on screen.

Pass: under 30 seconds, and no permission question of any kind (notifications, location, contacts,
photos) appeared on the way.

## 2. Widgets in StandBy (REQ-SKY-005)

1. Add the small and the medium A Sky Away widget to your home screen.
2. Charge the phone on its side with the screen locked, so StandBy starts.
3. Swipe to the A Sky Away widget.
4. Then do the same in a dark room, so StandBy switches to its red night look.

Pass: the sky fills the widget and the time and text are easy to read. In the night look the sky
is dim and the text is readable in red.

## 3. Place photo (REQ-PLC-006)

1. In Settings, open a person, add a photo, then look at the main screen, Their day and the
   widgets.
2. Remove the photo again.

Pass: the photo shows as a small round window with a white ring at the bottom right of the sky, and
it is gone everywhere after removing it. It does not appear on the shared sky card.

## 4. Siri, in English and in Dutch (REQ-SYS-001)

With the phone set to English, then to Dutch, ask Siri (replace Mama with your person's name):

- "What time is it at Mama in A Sky Away"
- "Is it a good time to call Mama in A Sky Away"
- "Show Mama's sky in A Sky Away"

Then turn on airplane mode and ask the first two again.

Pass: each one answers correctly, also in airplane mode.

## 5. Control (iOS 18 or later, REQ-SYS-002)

1. Add the A Sky Away control to Control Center and to the Lock Screen, and choose a person.
2. Tap it: Their day for that person opens.
3. Delete that person in the app, then tap the control again.

Pass: after deleting, the control opens the first remaining person.

## 6. Awake reminder (REQ-DAY-006)

1. In Settings, open a person and turn on the awake reminder.
2. Wait for their call window to open.

Pass: one notification arrives when the window opens, not more.

## 7. Send feedback (REQ-SET-001)

1. In Settings, tap Send feedback.

Pass: a mail draft opens with the app version and iOS version in it, and nothing else attached.
If you have no mail app set up, the row is not shown.

## Not covered here

- The daylight-saving notice (REQ-DAY-007) can only be checked in the days before a clock change;
  the next one in Europe is on 28 March 2027.
- Arabic right-to-left layout is checked when Arabic ships, with a native speaker.
- The device measurements in `docs/nfr-results.md` (cold start, city search speed, widget memory)
  need Xcode and a connected iPhone; testers cannot run them.
