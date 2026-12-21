# Payables Agent: Business Skills opt-in review

Opus 5.5 reviewed [commit c95d9279bc](https://github.com/microsoft/BCApps/commit/c95d9279bcaf48c4de122b05403bc7d70b59453a) against `7ab2bc15a0` on 2026-12-21.
The review found no confirmed new production defects. It identified two test gaps and a possible interaction with existing V1 behavior.
This was a source review only. No builds or tests ran, and no fixes were applied.

## Medium: Tests bypass the normal agent lookup and Update flow

[PASetupTests.Codeunit.al, lines 130-158](test/src/PASetupTests.Codeunit.al#L130-L158) loads configuration with `CreateAgentUser` set to `false`.
That skips the [agent lookup used by the page](app/Flows/Configuration/PASetupUpdateParameters.Codeunit.al#L49-L76).
The tests also call `Proposal.ApplySetup(false)` directly, bypassing [the assignment of the saved agent ID](app/Flows/Configuration/PASetupUpdate.Codeunit.al#L160-L165).

The company setup and per-agent record hold the same value in these tests. The page assertion would still pass if the per-agent read were removed.

**Suggested coverage:** Make the two stored values disagree and verify the page shows the resolved agent's preference.
Exercise the first Update for a new agent and verify the preference is saved against the ID returned by agent creation.

## Medium: Refreshing the toggle may re-enable email monitoring on V1

This behavior predates the change and has not been reproduced at runtime.

1. Activate the V1 agent in the setup dialog.
2. Clear **Monitor emails**.
3. Turn on **Use business skills** without closing the dialog.

The [toggle refreshes the page](app/Flows/Configuration/PayablesAgentSetup.Page.al#L388-L397).
The [existing refresh logic](app/Flows/Configuration/PayablesAgentSetup.Page.al#L469-L491) may have already consumed the flag that keeps monitoring off.
If the activation state still counts as changed, the next refresh can turn monitoring back on.
Update may then require a mailbox or email review policy.

**Expected behavior:** Changing Business Skills preserves the user's explicit monitoring choice.

## Low: Agent replacement and Cancel lack direct coverage

[The isolation and discard checks](test/src/PASetupTests.Codeunit.al#L89-L121) use an unknown GUID and clear an in-memory proposal.
They do not exercise a change of agent or the [page's Cancel action](app/Flows/Configuration/PayablesAgentSetup.Page.al#L501-L528).

**Suggested coverage:** Enable Business Skills for agent A, then associate the company with agent B.
Verify B starts with Business Skills off and A remains opted in.
Change the toggle on the page, choose **Cancel**, and reopen setup. Verify both the displayed and runtime preferences are unchanged.
