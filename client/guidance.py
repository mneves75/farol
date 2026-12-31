"""Turn a service snapshot into actions. Guidance never changes the host."""

ACTIONS = {
    "id_in_use": "Use follow only if this is your original request. Otherwise reconcile with the operator.",
    "lookup_failed": "Check access and reconcile the saved ID before considering another request.",
    "unconfirmed_job": "Have the operator reconcile the same ID against the queue and backup history.",
    "unexpected_job": "Reconcile the saved ID and enrollment with the operator before taking further action.",
    "job_stopped": "Review the original job's disposition and cleanup with the operator.",
    "unverified_artifact": "Compare the saved expectations and artifact with the operator.",
    "admission_closed": "Run diagnose again to identify the admission blocker.",
    "signal_lost": "Check the private route and host key, then ask the operator to confirm power and unlock.",
    "invalid_health": "Ask the operator to check the client and coordinator versions.",
    "host_not_qualified": "Review the live host plan and its blockers with the operator.",
    "profile_drift": "Compare the installed profile with the approved plan before continuing.",
    "qualification_required": "Have the operator run the qualification drills.",
    "drained": "Ask the operator why admission is paused before requesting resume.",
    "reconciliation_required": "Have the operator reconcile held IDs and confirm the old executor is gone.",
    "worker_offline": "Ask the operator to check the worker and its last poll.",
    "worker_not_ready": "Check the selected toolchain and worker profile with the operator.",
    "disabled_by_policy": "Choose an enabled recipe or request a policy review.",
    "canary_required": "Wait for the worker proof or run the guided canary.",
    "busy": "Wait for the current job to finish.",
    "queue_full": "Wait for a queue slot. Do not resubmit pending work.",
    "thermal_pressure": "Let the machine cool before checking again.",
    "memory_pressure": "Wait for memory pressure to fall.",
    "unknown_pressure": "Have the operator check the memory pressure probe.",
    "disk_reserve": "Have the operator restore the disk reserve plus the job allowance.",
    "unknown_capacity": "Check access to the state volume with the operator.",
    "insufficient_capacity": "Check free disk space and queue database size with the operator.",
    "unconfirmed_enrollment": "Reconcile the original ID, origin and enrollment with the operator.",
    "no_recent_export": "Ask the operator to verify a fresh encrypted off-host export.",
    "work_unverified": "Check a fresh canary using its saved ID, origin and epoch.",
    "restore_unproven": "On an isolated restore, compare the archived canary and a fresh one.",
}


def actions(reasons):
    return [{"reason": reason, "action": ACTIONS.get(reason, "Review this blocker with the operator.")}
            for reason in dict.fromkeys(reasons)]


def valid_reasons(value):
    return isinstance(value, list) and all(isinstance(k, str) for k in value)


def valid_snapshot(snapshot):
    limits = snapshot.get("capacity")
    return (valid_reasons(snapshot.get("reasons"))
            and isinstance(limits, dict) and type(limits.get("maxQueue")) is int and limits["maxQueue"] > 0
            and all(type(snapshot.get(k)) is int and snapshot[k] >= 0 for k in ("held", "active", "queued"))
            and all(type(snapshot.get(k)) is bool for k in ("healthy", "drained", "qualified"))
            and (snapshot["healthy"] or bool(snapshot["reasons"])))


def blockers(snapshot):
    if not valid_snapshot(snapshot):
        return ["invalid_health"]
    result = list(snapshot["reasons"])
    if snapshot["drained"]:
        result.append("drained")
    if not snapshot["qualified"]:
        result.append("qualification_required")
    if snapshot["held"]:
        result.append("reconciliation_required")
    if snapshot["active"]:
        result.append("busy")
    if snapshot["queued"] >= snapshot["capacity"]["maxQueue"]:
        result.append("queue_full")
    return result


def canary_blockers(snapshot):
    # A canary may itself supply the missing proof. All other barriers stand.
    result = [k for k in blockers(snapshot) if k != "canary_required"]
    recipes = snapshot.get("recipes")
    recipe = recipes.get("canary") if isinstance(recipes, dict) else None
    if not isinstance(recipe, dict) or not valid_reasons(recipe.get("reasons")):
        return result or ["invalid_health"]
    result.extend(recipe["reasons"])
    if recipe.get("available") is not True and not result:
        result.append("worker_not_ready")
    return result
