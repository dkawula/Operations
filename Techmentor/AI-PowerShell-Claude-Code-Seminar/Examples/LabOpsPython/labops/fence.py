"""The lab fence, flipped from Assert-AzLabFence. Refuses anything that is not clearly the lab."""
import re

DENY_WORDS = ("prod", "production", "customer")


class FenceError(RuntimeError):
    pass


def check_names(resource_group: str, subscription_name: str = "") -> None:
    if not re.fullmatch(r"rg-[a-z0-9-]+", resource_group or "") or "lab" not in resource_group:
        raise FenceError(f"REFUSED: '{resource_group}' is not a lab resource group (must look like rg-...lab...).")
    low = (subscription_name or "").lower()
    if any(w in low for w in DENY_WORDS):
        raise FenceError(f"REFUSED: subscription '{subscription_name}' is on the deny list.")


def assert_fence(az, resource_group: str, action: str = "Delete", tag: str = "createdBy") -> dict:
    """Read-only checks before Start/Stop/Delete. Returns the group so callers can show it."""
    check_names(resource_group)
    if str(az("group", "exists", "-n", resource_group)).lower() not in ("true", "1"):
        raise FenceError(f"REFUSED: resource group '{resource_group}' does not exist.")
    group = az("group", "show", "-n", resource_group)
    tags = group.get("tags") or {}
    if action == "Delete":
        if not tags.get(tag):
            raise FenceError(f"REFUSED: '{resource_group}' has no '{tag}' tag, so it was not built by the kit.")
        locks = az("lock", "list", "-g", resource_group) or []
        if locks:
            raise FenceError(f"REFUSED: '{resource_group}' has {len(locks)} lock(s). Someone wants it kept.")
        for vnet in az("network", "vnet", "list", "-g", resource_group) or []:
            if vnet.get("virtualNetworkPeerings"):
                raise FenceError(f"REFUSED: VNet '{vnet.get('name')}' is peered. The lab must be an island.")
    return group
