# AI SDK

## Consumption reporting

`Copilot Quota.LogEntraUserAIConsumption` forwards V2 usage to the platform with the
calling app's ID and the capability's enum name as the resource name. Reuse the
consumption GUID on retries. A normal return confirms handoff, not persistence
or billing. Select the pipeline with `IsV2ConsumptionActive` before reporting;
the recorder doesn't fall back to V1.

`CanConsume(Guid)` evaluates quota for an explicit Entra principal using the
same evaluator as session quota. V2 is authoritative while active; otherwise,
the existing V1 fallback and `CLEAN30` behavior apply.
