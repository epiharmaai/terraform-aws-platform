"""Inspect a reviewed Terraform JSON plan without retaining or printing values.

Use from Terraform's pinned version; accepts its v1 plan format only.
Treat plans/state as sensitive even when the policy's findings are sanitized.
"""
import argparse
import json
from pathlib import Path
import re
import sys

REGIONS = {"eu-central-1", "eu-west-1"}
RESOURCES = {
    "terraform_data",
    "aws_vpc", "aws_internet_gateway", "aws_subnet", "aws_eip", "aws_nat_gateway",
    "aws_route_table", "aws_route", "aws_route_table_association", "aws_vpc_endpoint",
    "aws_security_group", "aws_vpc_security_group_ingress_rule", "aws_vpc_security_group_egress_rule",
    "aws_kms_key", "aws_kms_alias", "aws_db_subnet_group", "aws_db_parameter_group", "aws_db_instance",
    "aws_s3_bucket", "aws_s3_bucket_ownership_controls", "aws_s3_bucket_public_access_block",
    "aws_s3_bucket_versioning", "aws_s3_bucket_server_side_encryption_configuration", "aws_s3_bucket_policy",
    "aws_lb", "aws_lb_target_group", "aws_lb_listener", "aws_cloudwatch_log_group",
    "aws_iam_role", "aws_iam_role_policy", "aws_ecs_cluster", "aws_ecs_task_definition",
    "aws_ecs_service", "aws_cloudwatch_metric_alarm",
}
TAGGED = {
    "aws_vpc", "aws_subnet", "aws_nat_gateway", "aws_route_table", "aws_security_group",
    "aws_kms_key", "aws_db_instance", "aws_s3_bucket", "aws_lb", "aws_ecs_service",
    "aws_ecs_cluster", "aws_cloudwatch_log_group",
}
TAGS = {"Project", "Environment", "Owner", "ManagedBy"}
BOOL_RULES = {
    "aws_subnet": {"map_public_ip_on_launch": False},
    "aws_db_instance": {
        "publicly_accessible": False, "storage_encrypted": True,
        "manage_master_user_password": True, "skip_final_snapshot": False,
    },
    "aws_kms_key": {"enable_key_rotation": True},
    "aws_s3_bucket": {"force_destroy": False},
    "aws_s3_bucket_public_access_block": {
        "block_public_acls": True, "block_public_policy": True,
        "ignore_public_acls": True, "restrict_public_buckets": True,
    },
    "aws_ecs_service": {"enable_execute_command": False},
}
ACTIONS = {("no-op",), ("create",), ("update",), ("delete",), ("create", "delete"), ("delete", "create")}
SAFE_ADDRESS = re.compile(r"[A-Za-z0-9._\-\[\]\"/:]+")
MAX_BYTES = 16 * 1024 * 1024


def scalar(after, unknown, key):
    """Treat absent, wrong type, and unknown values differently from valid false."""
    if unknown.get(key) is True:
        return None
    return after.get(key)


def safely_address(address):
    return address if isinstance(address, str) and SAFE_ADDRESS.fullmatch(address) and len(address) < 201 else "(redacted address)"


def inspect(plan):
    findings, review = [], []
    def fail(address, code, message):
        findings.append(dict(address=address, code=code, message=message))

    if not isinstance(plan, dict) or not re.fullmatch(r"1\.\d+", str(plan.get("format_version", ""))):
        return {"pass": False, "findings": [{"address": "(plan)", "code": "FORMAT", "message": "Expected Terraform plan JSON v1"}], "review": []}
    if plan.get("errored") is True or plan.get("complete") is False:
        fail("(plan)", "INCOMPLETE", "Plan is errored or incomplete; investigate before review")
    changes = plan.get("resource_changes")
    if not isinstance(changes, list):
        fail("(plan)", "STRUCTURE", "Missing resource changes array")
        changes = []

    edge_group_id = None
    for row in changes:
        if isinstance(row, dict) and row.get("address") == 'module.network.aws_security_group.tier["edge"]':
            edge_after = (row.get("change") or {}).get("after") or {}
            if isinstance(edge_after, dict):
                edge_group_id = edge_after.get("id")
    for row in changes:
        if not isinstance(row, dict):
            fail("(plan)", "STRUCTURE", "Malformed resource change")
            continue
        if row.get("mode") == "data":
            continue
        address = safely_address(row.get("address"))
        typ = row.get("type")
        delta = row.get("change")
        if not isinstance(typ, str) or typ not in RESOURCES:
            fail(address, "RESOURCE_TYPE", "Resource type is not in this platform allowlist")
            continue
        if row.get("mode") != "managed" or not isinstance(delta, dict) or not isinstance(delta.get("actions"), list):
            fail(address, "STRUCTURE", "Malformed managed resource change")
            continue
        actions = tuple(delta["actions"])
        if any(not isinstance(action, str) for action in actions) or actions not in ACTIONS:
            fail(address, "ACTION", "Unknown Terraform action sequence")
            continue
        if "delete" in actions:
            fail(address, "REPLACEMENT" if "create" in actions else "DELETION", "Destructive change requires a separately reviewed migration")
        if actions == ("delete",):
            continue
        after, unknown = delta.get("after"), delta.get("after_unknown", {})
        if not isinstance(after, dict) or not isinstance(unknown, dict):
            fail(address, "STRUCTURE", "Missing after or unknown change fields")
            continue
        for key, expected in BOOL_RULES.get(typ, {}).items():
            if scalar(after, unknown, key) is not expected:
                fail(address, "SECURITY_FLAG", f"{key} must be known and {str(expected).lower()}")
        if typ in TAGGED:
            tags = scalar(after, unknown, "tags_all")
            if not isinstance(tags, dict) or any(not isinstance(tags.get(key), str) or not tags[key].strip() for key in TAGS):
                fail(address, "TAGS", "Missing required ownership tags in tags_all")
            elif tags["ManagedBy"] != "terraform" or tags["Environment"] not in {"dev", "stage", "prod"}:
                fail(address, "TAGS", "Invalid managed-by or environment tag")
        if typ == "aws_db_instance":
            tags = after.get("tags_all") or {}
            days = scalar(after, unknown, "backup_retention_period")
            minimum = 14 if isinstance(tags, dict) and tags.get("Environment") == "prod" else 7
            if type(days) not in {int,float} or not minimum <= days <= 35:
                fail(address, "BACKUP", "DB backup retention is outside the profile range")
            if minimum == 14 and (scalar(after, unknown, "multi_az") is not True or scalar(after, unknown, "deletion_protection") is not True):
                fail(address, "PROD_DB", "Production RDS needs Multi-AZ and deletion protection")
        if typ == "aws_ecs_service":
            network = scalar(after, unknown, "network_configuration")
            if not isinstance(network, list) or len(network) != 1 or not isinstance(network[0], dict) or network[0].get("assign_public_ip") is not False:
                fail(address, "PUBLIC_TASK", "Tasks must explicitly prohibit public IP addresses")
        if typ == "aws_vpc_security_group_ingress_rule":
            cidr = scalar(after, unknown, "cidr_ipv4")
            if scalar(after, unknown, "cidr_ipv6") not in {None, ""}:
                fail(address, "INGRESS", "IPv6 is not in this reference design")
            if cidr not in {None, ""}:
                first, last = scalar(after, unknown, "from_port"), scalar(after, unknown, "to_port")
                if (scalar(after, unknown, "ip_protocol") != "tcp" or first != last or first not in {80,443}
                    or not address.startswith("module.network.aws_vpc_security_group_ingress_rule.edge[")):
                    fail(address, "INGRESS", "CIDR-based ingress is restricted to named ALB rules on TCP ports 80 and 443")
                elif edge_group_id and scalar(after, unknown, "security_group_id") != edge_group_id:
                    fail(address, "INGRESS_TARGET", "Public ingress does not resolve to the edge security group")
                elif not edge_group_id:
                    review.append(dict(address=address, code="INGRESS_UNRESOLVED",
                                       message="Verify the configured edge security-group reference; its ID is not yet resolved"))
            elif unknown.get("cidr_ipv4") is True or unknown.get("cidr_ipv6") is True:
                fail(address, "INGRESS", "Ingress CIDR must not be unknown")
        if typ == "aws_iam_role_policy":
            policy = scalar(after, unknown, "policy")
            if policy is None and unknown.get("policy") is True:
                # A first-create KMS ARN may be unknown. This is a review
                # finding, never approval to apply the AWS plan automatically.
                review.append(dict(address=address, code="IAM_UNRESOLVED",
                                   message="Inspect source IAM scope and replan when computed ARNs resolve"))
            else:
                try:
                    statements = json.loads(policy)["Statement"]
                    if not isinstance(statements, list):
                        raise TypeError
                    for statement in statements:
                        if not isinstance(statement, dict) or "Effect" not in statement:
                            raise TypeError
                        if statement["Effect"] != "Allow":
                            continue
                        action = statement.get("Action", [])
                        resource = statement.get("Resource", [])
                        actions_list = [action] if isinstance(action, str) else action
                        resources = [resource] if isinstance(resource, str) else resource
                        if (not isinstance(actions_list, list) or not actions_list or
                            not isinstance(resources, list) or not resources or
                            not all(isinstance(a, str) for a in actions_list + resources)):
                            raise TypeError
                        if (any("*" in a or "?" in a for a in actions_list) or "NotAction" in statement or
                            "NotResource" in statement or
                            ("*" in resources and actions_list != ["ecr:GetAuthorizationToken"])):
                            fail(address, "BROAD_IAM", "Wildcard actions or all-resource grants are disallowed except ECR token retrieval")
                except (TypeError, KeyError, json.JSONDecodeError):
                    fail(address, "IAM_FORMAT", "IAM policy JSON is absent or invalid")

    if any(row.get("type", "").startswith("aws_") for row in changes if isinstance(row, dict) and isinstance(row.get("type"), str)):
        variables = plan.get("variables")
        region = variables.get("region", {}) if isinstance(variables, dict) else {}
        if not isinstance(region, dict) or not isinstance(region.get("value"), str) or region["value"] not in REGIONS:
            fail("(plan)", "REGION", "Expected an approved region input")
    return {"pass": not findings, "findings": findings, "review": review}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("plan_json", type=Path)
    args = parser.parse_args()
    try:
        if args.plan_json.stat().st_size > MAX_BYTES:
            raise ValueError
        with args.plan_json.open("r", encoding="utf-8") as file:
            plan = json.load(file)
        result = inspect(plan)
    except (OSError, ValueError, TypeError, RecursionError):
        print("Plan policy input could not be validated", file=sys.stderr)
        return 2
    print(json.dumps(result, indent=2))
    return 0 if result["pass"] else 1


if __name__ == "__main__":
    sys.exit(main())
