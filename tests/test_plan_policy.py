import copy
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from scripts.plan_policy import inspect

TAGS = {"Owner": "platform", "Project": "workbench", "Environment": "prod", "ManagedBy": "terraform"}


def change(typ, after, actions=None, unknown=None):
    return {
        "address": f"module.test.{typ}.example", "mode": "managed", "type": typ,
        "change": {"actions": actions or ["create"], "after": after, "after_unknown": unknown or {}},
    }


def plan(*resources, region="eu-central-1"):
    return {"format_version": "1.2", "complete": True, "variables": {"region": {"value": region}},
            "resource_changes": list(resources)}


DATABASE = change("aws_db_instance", {
    "publicly_accessible": False, "storage_encrypted": True, "manage_master_user_password": True,
    "skip_final_snapshot": False, "backup_retention_period": 14, "multi_az": True,
    "deletion_protection": True, "tags_all": TAGS,
})
BUCKET = change("aws_s3_bucket_public_access_block", {
    "block_public_acls": True, "block_public_policy": True,
    "ignore_public_acls": True, "restrict_public_buckets": True,
})
TASKS = change("aws_ecs_service", {
    "enable_execute_command": False, "network_configuration": [{"assign_public_ip": False}],
    "tags_all": TAGS,
})


class PolicyTest(unittest.TestCase):
    def assert_rejects(self, code, *resources, **params):
        result = inspect(plan(*resources, **params))
        self.assertFalse(result["pass"], result)
        self.assertIn(code, {finding["code"] for finding in result["findings"]})

    def test_allowed_hardened_plan(self):
        self.assertTrue(inspect(plan(DATABASE, BUCKET, TASKS))["pass"])

    def test_public_database(self):
        db = copy.deepcopy(DATABASE)
        db["change"]["after"]["publicly_accessible"] = True
        self.assert_rejects("SECURITY_FLAG", db)

    def test_unknown_database_encryption_fails_closed(self):
        db = copy.deepcopy(DATABASE)
        db["change"]["after_unknown"]["storage_encrypted"] = True
        self.assert_rejects("SECURITY_FLAG", db)

    def test_production_database_backup_and_availability(self):
        db = copy.deepcopy(DATABASE)
        db["change"]["after"].update(backup_retention_period=7, multi_az=False)
        self.assert_rejects("PROD_DB", db)
        self.assert_rejects("BACKUP", db)

    def test_deletion_and_both_replacement_orderings(self):
        for actions, code in [
            (["delete"], "DELETION"), (["delete", "create"], "REPLACEMENT"),
            (["create", "delete"], "REPLACEMENT"),
        ]:
            with self.subTest(actions=actions):
                candidate = copy.deepcopy(DATABASE)
                candidate["change"]["actions"] = actions
                self.assert_rejects(code, candidate)

    def test_public_s3_and_public_tasks(self):
        bucket, tasks = copy.deepcopy((BUCKET,TASKS))
        bucket["change"]["after"]["block_public_policy"] = False
        tasks["change"]["after"]["network_configuration"][0]["assign_public_ip"] = True
        self.assert_rejects("SECURITY_FLAG", bucket)
        self.assert_rejects("PUBLIC_TASK", tasks)

    def test_admin_ingress(self):
        rule = change("aws_vpc_security_group_ingress_rule", {
            "ip_protocol": "tcp", "from_port": 22, "to_port": 22, "cidr_ipv4": "0.0.0.0/0",
        })
        self.assert_rejects("INGRESS", rule)

    def test_edge_scope_and_resolved_target(self):
        edge = change("aws_security_group", {"id": "sg-edge", "tags_all": TAGS})
        edge["address"] = 'module.network.aws_security_group.tier["edge"]'
        rule = change("aws_vpc_security_group_ingress_rule", {
            "ip_protocol": "tcp", "from_port": 443, "to_port": 443,
            "cidr_ipv4": "0.0.0.0/0", "security_group_id": "sg-edge",
        })
        self.assert_rejects("INGRESS", edge, rule)
        rule["address"] = 'module.network.aws_vpc_security_group_ingress_rule.edge["0.0.0.0/0:443"]'
        self.assertTrue(inspect(plan(edge, rule))["pass"])
        rule["change"]["after"]["security_group_id"] = "sg-data"
        self.assert_rejects("INGRESS_TARGET", edge, rule)

    def test_regions_tags_and_resource_type(self):
        missing = copy.deepcopy(DATABASE)
        missing["change"]["after"]["tags_all"] = {}
        self.assert_rejects("TAGS", missing)
        self.assert_rejects("REGION", DATABASE, region="us-east-1")
        self.assert_rejects("RESOURCE_TYPE", change("aws_iam_user", {}))

    def test_iam_wildcard_exemption_specific_to_ecr_token(self):
        def role(action, resource="*"):
            return change("aws_iam_role_policy", {
                "policy": json.dumps({"Statement": [{"Effect": "Allow", "Action": action, "Resource": resource}]}),
            })
        self.assertTrue(inspect(plan(role(["ecr:GetAuthorizationToken"])))["pass"])
        self.assert_rejects("BROAD_IAM", role("s3:*", "arn:aws:s3:::example"))
        self.assert_rejects("BROAD_IAM", role(["ecr:GetAuthorizationToken", "s3:GetObject"]))

    def test_unresolved_iam_report_is_explicit_review_finding(self):
        role = change("aws_iam_role_policy", {}, unknown={"policy": True})
        result = inspect(plan(role))
        self.assertTrue(result["pass"])
        self.assertEqual(["IAM_UNRESOLVED"], [r["code"] for r in result["review"]])

    def test_malformed_incomplete_and_error_plans(self):
        for fixture in [{}, {"format_version": "1.2"}, plan() | {"complete": False}, plan() | {"errored": True}]:
            with self.subTest(fixture=fixture):
                self.assertFalse(inspect(fixture)["pass"])

    def test_cli_exit_and_sanitized_output(self):
        bad = copy.deepcopy(DATABASE)
        bad["change"]["after"]["publicly_accessible"] = True
        bad["change"]["after"]["password"] = "FAKE-value-not-in-diagnostics"
        with tempfile.TemporaryDirectory() as root:
            filename = Path(root) / "fixture.json"
            filename.write_text(json.dumps(plan(bad)), encoding="utf-8")
            execution = subprocess.run(
                [sys.executable, "-m", "scripts.plan_policy", str(filename)],
                text=True, capture_output=True, check=False,
            )
        self.assertEqual(1, execution.returncode)
        self.assertNotIn("FAKE-value-not-in-diagnostics", execution.stdout + execution.stderr)


if __name__ == "__main__":
    unittest.main()
