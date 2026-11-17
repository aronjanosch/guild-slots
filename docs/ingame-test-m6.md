# In-game test: polish (milestone 6)

One character is enough. Restart the client first (new file in the TOC), then
`/console scriptErrors 1`.

1. **Minimap button.** A round coin button sits on the minimap edge, lower left. Hovering it
   shows "Guild Slots" with the click hints (the officer line only for officers).
2. Left click opens the slot window, a second click closes it. Right click opens the officer window
   for an officer and does nothing for a member.
3. Drag the button around the minimap: it stays on the edge. `/reload`: it is where you left it.
4. `/gs minimap` hides it with a chat line, a second `/gs minimap` shows it again. Hidden survives
   a `/reload`.
5. **Symbols.** Spin a few rounds in solo and guild mode: the symbols look as sharp as before,
   including the large icon in the free-game intro.
6. **Old data.** Log in with a character in the guild that played before this version: the
   balance, the purchase list in the officer window (Tokens tab) and the payout history are still
   there. No Lua error at login.
7. **Self-test switch.** With the TOC version `0.11.0-dev` the officer window shows "Test only" as
   before. Change the version in `GuildSlots.toc` to `0.11.0` and restart the client: the switch
   and its hint are gone, and granting tokens to yourself is refused. Set `-dev` back afterwards.
