# S17 tasks: ios-manage-and-polish

Layer 7b (after S16, before S12) · 14h · requires macOS

Added 2026-12-11 after an owner review of missing UX: managing places (spec 0.2.1), the place
photo, and settings and paywall gaps found in the iOS screens (spec 0.2.2). Not in
`sprint-plan.md`, which predates it. New copy keys in `/docs/strings` need owner approval before
they are added; the proposed keys are listed in the owner conversation of 2026-12-11.

Test on the Mac first (local simulator runs are free); push once, with the S17 work batched, and
ask before that push (GitHub macOS minutes are scarce).

<tasks sprint="S17">
  <task id="T111" type="test">
    <title>Manage places tests</title>
    <depends></depends>
    <reqs>REQ-PLC-005, REQ-PLC-003</reqs>
    <files>/ios/MeanwhileTests/ManagePlacesTests.swift, /ios/MeanwhileUITests/*.swift</files>
    <acceptance>Delete removes the place from the store, widgets fall back to the first remaining place or the empty state, pending notifications and moment history for it are gone; free tier with locked places: deleting the live place makes the oldest remaining place live; deleting the only place returns to onboarding; cancel changes nothing; rename shows everywhere without a network request; reorder updates the list, widget picker and Control picker. UI test: swipe to delete with confirmation.</acceptance>
  </task>
  <task id="T112" type="impl">
    <title>Place list with rename, reorder and delete</title>
    <depends>T111</depends>
    <reqs>REQ-PLC-005, REQ-SET-001</reqs>
    <files>/ios/Meanwhile/Views/Settings/*.swift, /ios/Meanwhile/App/AppModel.swift</files>
    <acceptance>T111 passes; a "People" section in Settings with swipe to delete and drag to reorder; per-place screen with name field, waking hours, awake reminder, photo and a destructive "Delete {name}" button; confirmation dialog for every delete; uses the existing AppModel delete, rename and move.</acceptance>
  </task>
  <task id="T113" type="impl">
    <title>Place photo, shown in their sky</title>
    <depends>T112</depends>
    <reqs>REQ-PLC-006, REQ-PLC-004</reqs>
    <files>/ios/MeanwhileKit/Places/*.swift, /ios/MeanwhileKit/Widget/Views/*.swift, /ios/Meanwhile/Views/*.swift, snapshot tests</files>
    <acceptance>PhotosPicker (no library permission) to add or replace; "Remove photo" with confirmation deletes the stored image data and reloads the widgets so every surface returns to the no-photo look (test it, and that deleting a place deletes its photo); stored downscaled (long side 512 px, JPEG) in the existing Place.photo; drawn as a round window with a white ring in the bottom trailing corner of the sky, on the hill, in the sky panel, Their day header, small and medium widgets and StandBy, not in accessory widgets; never in the sky card or a request. New snapshots with a photo (panel, Their day, small, medium, RTL, accessibility XXXL); existing no-photo snapshots unchanged. Share simulator screenshots with the owner before pushing.</acceptance>
  </task>
  <task id="T114" type="impl">
    <title>Restore and manage subscription in Settings</title>
    <depends></depends>
    <reqs>REQ-SET-001, REQ-PAY-001</reqs>
    <files>/ios/Meanwhile/Views/Settings/SettingsScreen.swift, /ios/Meanwhile/Store/Store.swift</files>
    <acceptance>The Settings restore button calls the same Store.restore() as the paywall and shows the outcome; "Manage subscription" (showManageSubscriptions) only while a subscription is active; StoreKit configuration tests.</acceptance>
  </task>
  <task id="T115" type="impl">
    <title>Terms of Use and privacy links on the paywall</title>
    <depends></depends>
    <reqs>REQ-PAY-001</reqs>
    <files>/ios/Meanwhile/Views/Paywall.swift, /ios/Meanwhile/App/AppConfig.swift</files>
    <acceptance>Links to the Terms of Use (Apple standard EULA URL until the owner has their own) and the privacy policy, under the renewal terms; reachable with VoiceOver; UI test asserts both links exist.</acceptance>
  </task>
  <task id="T116" type="impl">
    <title>Notifications-off state</title>
    <depends></depends>
    <reqs>REQ-SET-001, REQ-MOM-004</reqs>
    <files>/ios/Meanwhile/Views/Settings/*.swift, /ios/Meanwhile/Push/PermissionCoordinator.swift</files>
    <acceptance>When authorization is denied, the notification section shows a "Notifications are off" line and a button that opens the app's page in the system Settings (UIApplication.openNotificationSettingsURLString); the status is re-read when the app returns to the foreground; unit test with the fake notification client.</acceptance>
  </task>
  <task id="T117" type="impl">
    <title>Send feedback</title>
    <depends></depends>
    <reqs>REQ-SET-001</reqs>
    <files>/ios/Meanwhile/Views/Settings/SettingsScreen.swift, /ios/Meanwhile/App/AppConfig.swift</files>
    <acceptance>"Send feedback" opens a mail draft (mailto) to AppConfig.supportEmail (placeholder until the owner picks an address) with app version and iOS version in the body; nothing else attached; hidden when the device cannot open mail links.</acceptance>
  </task>
  <task id="T118" type="impl">
    <title>Warnings disclaimer</title>
    <depends></depends>
    <reqs>REQ-MOM-006</reqs>
    <files>/ios/Meanwhile/Views/Settings/*.swift, /ios/Meanwhile/Views/SkyCard.swift</files>
    <acceptance>The owner-approved note in About, as the footer of the notification toggles in Settings, and on the sky card of storm, earthquake and hazard_alert moments; not in notification text; snapshot or UI test for each place, including XXXL and RTL. The web /s/ page part is noted for the web sprint and not built here.</acceptance>
  </task>
</tasks>
