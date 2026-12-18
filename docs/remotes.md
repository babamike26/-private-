# Remotes: server authority and input checks

The server owns the game state. A client only asks; the server checks every packet and decides. An exploiter can
send any value, at any rate, on any RemoteEvent in ReplicatedStorage, including the ones the server only fires.

## The list

Every RemoteEvent and RemoteFunction is listed in `src/shared/Net/Remotes.luau`: its name, the file that owns it,
where it is made (code or Studio), and for each client-to-server action the argument checks and the flood gap.
Checks are in `src/shared/Net/Guard.luau`: `boolean`, `oneOf(...)`, `number(min, max)`, `integer(min, max)`,
`text(maxLength)`, `point(maxCoord?)` (finite position), `direction(min?, max?)` (finite, returns a unit vector).

## Rules for a server handler

1. Check every packet through its gate, before anything else that reads the arguments:

   ```lua
   local gate = Remotes.gate("BuildBattle")
   remote.OnServerEvent:Connect(function(player: Player, ...: any)
       local valid, action, a, b = gate:check(player, ...)
       if not valid then
           return
       end
   ```

   The gate rejects an unknown action, a wrong type, NaN or infinite numbers, a value out of range, extra
   arguments, and packets faster than the action's gap. A bad packet is dropped silently (a Studio warning at most
   once a second per player). Never kick, never error.
2. Check the sender: the player is in this round, alive, on the right team or seat, and allowed this action in
   this phase. Admin actions check `IsAdmin` first.
3. Check the game rule on the server: cooldowns, reach and distance from the player's own character, ammo and
   limits. The gate gap only stops floods; the game cooldown stays in the game code.
4. Take positions, speeds and hits from the server. A client value is a wish (an aim point, a direction), never
   a result (a hit, a score, damage, a position to teleport to).
5. Never trust a part the client owns (`SetNetworkOwner(player)`): read it, clamp what it can change (for example,
   progress moves forward only a few studs per check), and decide wins on the server.
6. No RemoteFunction from server to client (`InvokeClient`): a client can hang it.

## Adding or changing a remote

1. Add or change its entry in `Remotes.luau` in the same PR as the handler.
2. Make the handler use `Remotes.gate(name)`.
3. `lune run tools/lune/run-tests.luau`: `tests/Net/` sends bad packets to every listed remote and checks that
   each server handler file has a gate.

review-grade fails a PR where a changed server file has more handlers than `Remotes.gate(` calls. PR grading
scores input safety on every PR that touches a handler.
