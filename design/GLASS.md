# Pip on iOS 27

[Design guide](README.md) · [Keyboard layouts](FEATURES.md#message-box-above-the-keyboard) · [Feature atlas](FEATURES.md)

**App verdict — needs rework.** In the iOS 26 simulator review of the first version, the message field sat on an opaque band and photos stopped abruptly below the title. Filter and Settings shared a background. New chat was absent beside Search. Keep the existing native lists, solid network chips, bubbles, grouped settings and message context menu. Apply the changes below in order. The boards show intended hierarchy and overlap. iOS determines the final optics.

## Platform decisions

- **iOS 27** improves diffusion over busy content and lets people adjust glass from clear to tinted. Adopted controls inherit this at runtime. Building with the 27 SDK enables new APIs and system defaults. It won't convert a custom fill, outline or material into Liquid Glass. Use one design on 26 and 27. Test both. [Apple’s design update](https://developer.apple.com/videos/play/wwdc2026/101/) · [Adoption guide](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)
- **iOS 26+** uses native bars, menus, sheets and buttons. Use regular glass for floating controls over chat text and photos. Reserve tint for one primary action per group. Content keeps the [Pip palette](README.md#visual-system). Leave system controls free of extra backgrounds, gradients, strokes, shadows and blur. [Materials](https://developer.apple.com/design/human-interface-guidelines/materials) · [Custom glass](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views)
- **iOS 17–18** uses the same content, actions and geometry. Keep native navigation, menus, sheets and forms. Replace each custom safe-area bar with `.safeAreaInset(edge:spacing:content:)` at zero spacing. Use `.background(.regularMaterial, in: shape)` on individual floating shapes, `.buttonStyle(.plain)` on neutral glyph buttons with that background, and `.buttonStyle(.borderedProminent)` with Pip tint for primary actions. Omit glass containers, toolbar spacers and scroll edge modifiers. Use the normal system bar background at the top. Keep resting content clear of controls.

## Message box above the keyboard

[All ten states in light and dark](FEATURES.md#message-box-above-the-keyboard)

<img src="mockups/flows/keyboard-reply.png" width="31%" alt="Reply and draft in the same field"> <img src="mockups/flows/keyboard-scroll-dark.png" width="31%" alt="Photos passing behind the message field in dark mode"> <img src="mockups/flows/keyboard-ax.png" width="31%" alt="Large text and keyboard">

### ConversationView.swift

1. Place the composer in `.safeAreaBar(edge: .bottom, spacing: 0)`. Remove the full-width backgrounds on the composer and typing strip. Keep the conversation canvas behind the timeline. Put any network warning in a top safe-area bar as a solid content card. Let the timeline extend beneath both bars.
2. Use one `GlassEffectContainer(spacing: 4)` around a bottom-aligned `HStack` with 8 pt gaps and 16 pt outer insets. Keep **three distinct shapes**. The glass spacing is smaller than the visible gap to prevent joining. Apply no effect to the stack. No union or morph between buttons. Each 48 pt side control is circular using `.buttonBorderShape(.circle)` with the style below. The flexible centre is 258 pt wide on a 402 pt phone.
3. Put the optional excerpt and `TextField("Message", text: …, axis: .vertical)` in one padded `VStack`. Use `.textFieldStyle(.plain)`, Body, `.lineLimit(1...6)` and a 48 pt minimum height. Allow 16–17 pt horizontally and 13 pt vertically at default size. Apply **one** `.glassEffect(.regular, in: .rect(cornerRadius: 24))` after sizing. Use the field’s own interaction and caret. Leave the compound shape noninteractive so selection and Cancel work independently.
4. The single line forms a capsule. Keep continuous 24 pt corners as the field grows. The system keyboard is a separate sibling with its own corners. Never measure its radius or draw a connecting background. Use `ConcentricRectangle()` on 26+ only for a shape nested in a rounded parent, such as a custom inset panel in a sheet. On 17–18 use `RoundedRectangle(cornerRadius: 20, style: .continuous)` there. The [iOS 27 corner geometry APIs](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes) are unnecessary here. [Layout](https://developer.apple.com/design/human-interface-guidelines/layout)

These rules, the keyboard movement below and the 17–18 substitutions apply to every row.

| State | Surfaces and interaction |
| --- | --- |
| Empty | Attach `Menu` and Mic use `.buttonStyle(.glass)`. A whitespace-only draft has no Send action. Return inserts a newline. |
| Typing | Replace Mic in its existing slot with `arrow.up`, `.buttonStyle(.glassProminent)` and `.tint(Theme.action)`. Keep focus and the insertion point. Use `.disabled` for pending or unavailable actions. Put connectivity or character-limit text above the field. |
| Six lines | Grow upward by the actual Body line height, about 22 pt per line and 158 pt total on the board. Scroll the text internally thereafter. Keep the caret visible and the two buttons at the bottom. |
| Reply | Add about 60 pt inside the centre shape. Show author and one-line excerpt in Footnote, a 3 pt accent rule, a plain 44 pt Cancel hit area and a hairline above the draft. Cancel removes only the target. |
| Edit | Replace author with “Editing message” and quote the original. Remove Attach and expand the field to 314 pt at this width. Use a prominent checkmark labelled Save. Cancel restores the prior draft. Retain keyboard focus. |
| Mentions | Place a solid grouped list 8 pt above the row, 16 pt from each side, radius 22 pt. Show up to three 66 pt rows then scroll. Insert the chosen person at the caret and keep focus. Never apply glass to the results. |
| Recording | Resign focus. In `VoiceViews.swift` replace the solid recording bar with regular circular Discard, a single regular 48 pt waveform and timer capsule, and a regular circle with a red Stop square. Stop enters review with Play inside and prominent Send at trailing. Preserve a voice reply inside the centre shape. |
| Scrolling | Allow media to diffuse behind both edges. Show Latest when away from the end, 8 pt above the topmost composer accessory and 16 pt from trailing. Use a 44 pt `.glass` circle with `chevron.down`, or a capsule with count or “Latest” when viewing a search hit. |
| Large text | Scale Body and the excerpt. A 34 pt line takes a 60 pt field on the board. Widen bubbles to 95% if needed. If six lines would crowd out the conversation, lower the visible line count and scroll inside. Keep Send and Cancel accessible. |
| Reduced transparency | Retain geometry. Use system adaptation on native controls. For any custom surface still transmitting content, replace its material with opaque grouped background. With Increase Contrast add a 1 pt contrasting boundary where needed. The boards show both settings together. |

### Keyboard movement and scroll edges

- **Open.** Keep the bottom of the controls **12 pt above the docked keyboard**, including its prediction bar. This is Pip spacing. On the board the keyboard starts at y 543 and the controls end at y 531. Use the live safe area. Never hard-code keyboard height, infer it from focus, or ignore the keyboard safe area.
- **Close.** Rest on the bottom safe-area guide, at least 12 pt from the physical edge. On these boards the resting baseline for the bottom edge is y 840. With a hardware keyboard follow the actual unobscured area. Retain the selected reply, draft and caret.
- **Drag.** Track and reverse the interactive dismissal with the keyboard. Use `.scrollDismissesKeyboard(.interactively)` for SwiftUI or keep `keyboardDismissMode = .interactive` on the existing table. Apply no second animation. If UIKit hosts the controls, use [UIKeyboardLayoutGuide](https://developer.apple.com/documentation/uikit/uikeyboardlayoutguide) as the sole positioning source, respecting the resting limit. Avoid stacking manual offsets and automatic avoidance.
- **Anchor.** At latest, leave 16 pt between the last bubble and the uppermost composer surface. Recompute on line growth, typing, suggestions, recording and keyboard changes. When reading earlier messages, keep the same visible event at its screen position through layout changes. A cancelled drag restores that position. Keep the current user scroll gesture in control.

**MessageTable.swift** — extend the scrollable viewport behind the navigation bar and composer. At rest use insets to clear the controls. During scrolling, let the system diffuse photos and text before they reach the title and input. Prefer the default `.scrollEdgeEffectStyle(.automatic, for: [.top, .bottom])`. A fixed blur or gradient would also obscure the resting rows. Apple documents a [soft edge issue with the 26 SDK on iOS 27 before 27.3](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27_3-release-notes). Avoid forcing `.soft` on that combination.

The embedded table is inverted. Verify that both edges actually activate. If SwiftUI fails to associate a custom bar with the table, attach a [UIScrollEdgeElementContainerInteraction](https://developer.apple.com/documentation/uikit/uiscrolledgeelementcontainerinteraction) to its UIKit overlay container. Assign `scrollView` and `edge` for the affected edge. Verify `topEdgeEffect` and `bottomEdgeEffect` visually after the transform. Avoid duplicate effects. [Scroll views](https://developer.apple.com/design/human-interface-guidelines/scroll-views)

If retaining `.never`, replace fixed 10 pt insets with measured overlap plus breathing room, once. The visual bottom maps to the table’s top inset. Distance to latest is `contentOffset.y + adjustedContentInset.top`. Target `-adjustedContentInset.top` for Latest. Use proximity only for button visibility. Require the latest message’s end to be visible above all controls in the active conversation before marking through it. Test with a tall photo, a partial drag and a new arrival while reading history.

## Inbox, search and navigation

| File | iOS 26 and 27 | iOS 17 and 18 |
| --- | --- | --- |
| InboxView.swift | Keep `NavigationStack`, `.toolbarTitleDisplayMode(.inlineLarge)` and the plain `List`. Split the trailing group into Filter `Menu`, `ToolbarSpacer(.fixed, placement: .topBarTrailing)`, then Settings. Use separate `ToolbarItem(placement: .topBarTrailing)` entries. Use a photo if available, otherwise `person.crop.circle`. Show connection progress with the status row. | Keep the standard title and trailing buttons. Put secondary options into More when narrow. |
| InboxView.swift, SearchResults.swift | Keep one `.searchable(text:isPresented:prompt:)`. In the bottom toolbar put `DefaultToolbarItem(kind: .search, placement: .bottomBar)`, `ToolbarSpacer(.fixed, placement: .bottomBar)`, then `ToolbarItem(placement: .bottomBar)` with `square.and.pencil`, `.buttonStyle(.glassProminent)` and action tint. Leave Search expanded. Remove New chat while searching. Preserve the shared filter row in results. | Use `.searchable(text:isPresented:placement:prompt:)` with `.navigationBarDrawer(displayMode: .always)`. Put New chat in the trailing top toolbar. |
| InboxView.swift, ChatRow.swift | Keep the horizontal scope row in `.safeAreaBar(edge: .top)`. Solid 34 pt capsules show content selection, with 44 pt hit areas. Keep the accessibility picker, solid initials, network badges, swipe actions and native context menu. For Undo use one regular glass capsule with label and plain button, 8 pt above Search. | Keep the existing top inset. Use a material capsule for Undo. |
| ConversationView.swift | Keep Back, `.principal` identity button and trailing More menu. Remove the Dynamic Type cap. At accessible sizes omit the avatar first, then move the wrapping name and network into a visible header below the bar if needed. Keep a single accessible details button. Use native Close in the photo viewer, or `.buttonStyle(.glass)` in a circle over media. | Same navigation and text behaviour. Use the existing material close button over media. |

[Apple’s bottom search example](https://developer.apple.com/videos/play/wwdc2025/323/) · [Search fields](https://developer.apple.com/design/human-interface-guidelines/search-fields) · [Toolbars](https://developer.apple.com/design/human-interface-guidelines/toolbars) · [Lists](https://developer.apple.com/design/human-interface-guidelines/lists-and-tables)

With the [27 SDK](https://developer.apple.com/documentation/updates/swiftui) on iOS 27, give New chat `.visibilityPriority(.high)` if space is constrained. `ToolbarOverflowMenu` can collect low-priority actions as the app grows. Keep the existing labelled Filter and More menus for their specific tasks. Leave `.topBarPinnedTrailing` and toolbar minimization at system defaults unless a control must stay fixed. Avoid a custom navigation background. Keep 27-only symbols out of builds using the 26 SDK.

## Other screens and shared controls

- **AttachmentViews.swift, MessageRow.swift** — remove the attachment control’s drawn ring. Use the regular circular glass menu button. Keep a short anchored [Menu](https://developer.apple.com/design/human-interface-guidelines/menus) for available sources. Use native capture and pickers. Use a sheet when the later tray needs browsing. Keep the caption field, playback controls inside messages, reactions and quotes as content. Retain `.contextMenu` with `ControlGroup` and `.controlGroupStyle(.palette)`. Show up to six quick reactions or five and More when available. Group destructive actions separately.
- **SettingsView.swift and task sheets** — keep the grouped `Form`, native `.sheet`, inner navigation stack, Close or `.cancellationAction` and a single `.confirmationAction` when needed. Use `.presentationDetents([.medium, .large])` for expandable tasks, large for Settings and New chat. Let iOS own inset corners, grabber and the change to a more opaque large sheet. Keep contact lookup, lists and form rows solid. Use `.alert` or `.confirmationDialog` for destructive confirmation. [Sheets](https://developer.apple.com/design/human-interface-guidelines/sheets)
- **SignInView.swift, NetworkScreen.swift, RootView.swift, Theme.swift** — use `.buttonStyle(.borderedProminent)`, `.buttonBorderShape(.capsule)` and `.disabled` for inline primary actions on every version. Remove manual disabled opacity. Keep sync and recovery screens on the content canvas. Scope tint to primary and selected actions. Keep passive toolbar symbols neutral and allow system contrast adaptation.
- **Reusable floating actions** — group related commands like formatting in one toolbar group or a single `.glassEffect(.regular, in: .capsule)` around plain buttons. Leave 8 pt between separate rows. A standalone floating confirmation uses `.glassProminent`. Use the 17–18 substitutions above. Keep request previews, typing notices, warnings, capability explanations, member results and shared media on solid surfaces. Notification presentation belongs to the system.

## App icon

**Move to Icon Composer.** Keep the approved [original bird](icon/pip.svg) at the same scale and position. Use a 1024 × 1024 square. Create the yellow background in Composer with the original gradient #FFEB6D → #FFCA14 → #FFAD09. Import the aligned SVGs back to front without fitting each shape to the canvas.

| Layer | Fill in Composer |
| --- | --- |
| [Beak](icon/layers/beak.svg) | #FF732C → #F03210 |
| [Body](icon/layers/body.svg) | #292538 → #11101B |
| [Eye](icon/layers/eye.svg) | #FFFDF3 |
| [Wing](icon/layers/wing.svg) | #FFFFFF → #FFF4C6 |

Keep the silhouette dense and use subtle system depth. No baked shadow, corner mask or highlight. Default and dark retain a black bird on yellow. Adjust brightness in dark if needed. Preview the system clear and tinted variants in light and dark. Tune the monochrome layers so the eye and wing remain distinct at Settings size. Preserve the system tint choice. Keep [pip.png](icon/pip.png) for in-app branding and as the build fallback until the Mac preview passes. The supplied SVGs are inputs. Save the finished `.icon` in Xcode and verify the generated legacy appearances before replacing the flat asset. [App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons) · [Icon Composer](https://developer.apple.com/documentation/xcode/creating-your-app-icon-using-icon-composer)

## Acceptance checks

1. Compare [Inbox](mockups/light/inbox.png), [Reply](mockups/flows/keyboard-reply.png) and [Scrolling](mockups/flows/keyboard-scroll-dark.png) on 26 and 27. Test both ends of the 27 glass preference. Open, drag, cancel, rotate through keyboard types and dismiss. Check selection, suggestions, search cancellation, Back, hardware keyboard, new messages and the last row in short and long histories.
2. Repeat in true dark mode, with a bright photo, a dark photo and high-contrast text under each control. Check Reduce Transparency, Increase Contrast, Bold Text, VoiceOver and the largest Dynamic Type setting on a narrow phone. Use semantic foregrounds. Aim for 4.5:1 text and 3:1 control contrast. Ensure labels and Cancel targets remain reachable. [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility) · [Typography](https://developer.apple.com/design/human-interface-guidelines/typography)
3. With Reduce Motion, remove custom spring, scale, slide and morph effects. Use instant Latest scrolling, including the table’s `setContentOffset` call. Keep interactive tracking. Check 17–18 for a complete navigation path, readable fallback controls and correct insets. Static boards cannot verify these runtime behaviours.
