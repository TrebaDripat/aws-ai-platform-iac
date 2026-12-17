from __future__ import annotations

import re
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
TF_DIR = ROOT / "terraform"
WORKFLOWS_DIR = ROOT / ".github" / "workflows"


def _read_all_tf() -> dict[str, str]:
    files = sorted(TF_DIR.glob("*.tf"))
    assert len(files) >= 6, "Expected modular Terraform files"
    return {f.name: f.read_text(encoding="utf-8") for f in files}


def _strip_comments(hcl: str) -> str:
    cleaned: list[str] = []
    for line in hcl.splitlines():
        stripped = line.lstrip()
        if stripped.startswith("#") or stripped.startswith("//"):
            continue
        cleaned.append(line)
    return "\n".join(cleaned)


def test_hcl_balanced_delimiters():
    for name, content in _read_all_tf().items():
        body = _strip_comments(content)
        in_str = False
        escape = False
        brace_depth = 0
        bracket_depth = 0
        paren_depth = 0
        for ch in body:
            if escape:
                escape = False
                continue
            if ch == "\\" and in_str:
                escape = True
                continue
            if ch == '"':
                in_str = not in_str
                continue
            if in_str:
                continue
            if ch == "{":
                brace_depth += 1
            elif ch == "}":
                brace_depth -= 1
            elif ch == "[":
                bracket_depth += 1
            elif ch == "]":
                bracket_depth -= 1
            elif ch == "(":
                paren_depth += 1
            elif ch == ")":
                paren_depth -= 1
            assert brace_depth >= 0, f"Unbalanced '}}' in {name}"
            assert bracket_depth >= 0, f"Unbalanced ']' in {name}"
            assert paren_depth >= 0, f"Unbalanced ')' in {name}"
        assert not in_str, f"Unterminated string in {name}"
        assert brace_depth == 0, f"Unclosed '{{' in {name}"
        assert bracket_depth == 0, f"Unclosed '[' in {name}"
        assert paren_depth == 0, f"Unclosed '(' in {name}"


def test_all_referenced_variables_are_declared():
    tf_map = _read_all_tf()
    declared = set(
        re.findall(r'variable\s+"([a-zA-Z0-9_]+)"', tf_map["variables.tf"])
    )
    assert len(declared) >= 15

    referenced: set[str] = set()
    for content in tf_map.values():
        referenced.update(re.findall(r"\bvar\.([a-zA-Z0-9_]+)\b", _strip_comments(content)))

    undeclared = referenced - declared
    assert not undeclared, f"Undeclared Terraform variables referenced: {undeclared}"


def test_no_hardcoded_secrets_or_latest_tags():
    tf_map = _read_all_tf()
    for name, content in tf_map.items():
        assert "AKIA" not in content, f"Possible AWS access key in {name}"
        assert "sk-ant-" not in content and "sk-proj-" not in content, f"API secret in {name}"
        assert ":latest" not in content, f"Prohibited ':latest' tag found in {name}"


def test_security_groups_isolate_private_tiers():
    net = _read_all_tf()["network.tf"]
    # Extract private security group blocks and ensure zero 0.0.0.0/0 ingress
    for sg_name in ("ecs_tasks", "rds", "redis"):
        match = re.search(
            rf'resource\s+"aws_security_group"\s+"{sg_name}"\s*\{{(.*?)\n\}}',
            net,
            re.DOTALL,
        )
        assert match, f"Missing security group {sg_name}"
        sg_body = match.group(1)
        ingress_blocks = re.findall(r"ingress\s*\{(.*?)\}", sg_body, re.DOTALL)
        assert ingress_blocks, f"Expected ingress block in {sg_name}"
        for blk in ingress_blocks:
            assert "0.0.0.0/0" not in blk, f"Private SG '{sg_name}' must never expose 0.0.0.0/0 ingress"


def test_data_stores_and_ecr_hardening():
    data_tf = _read_all_tf()["data_stores.tf"]
    ecs_tf = _read_all_tf()["ecr_ecs.tf"]

    # RDS hardening
    assert "publicly_accessible             = false" in data_tf
    assert "storage_encrypted               = true" in data_tf
    assert "manage_master_user_password     = true" in data_tf

    # Redis hardening
    assert "at_rest_encryption_enabled = true" in data_tf
    assert "transit_encryption_enabled = true" in data_tf

    # ECR immutability + scan on push
    assert ecs_tf.count('image_tag_mutability = "IMMUTABLE"') == 2
    assert ecs_tf.count("scan_on_push = true") == 2

    # ECS auto-rollback circuit breaker on both services
    assert ecs_tf.count("deployment_circuit_breaker {") == 2
    assert ecs_tf.count("rollback = true") == 2


def test_oidc_scoped_without_static_keys():
    iam_tf = _read_all_tf()["iam_oidc.tf"]
    assert "token.actions.githubusercontent.com" in iam_tf
    assert "repo:${var.github_repository}:ref:refs/heads/main" in iam_tf
    assert "aws_iam_access_key" not in iam_tf


def test_github_actions_workflows_valid_yaml():
    wf_files = sorted(WORKFLOWS_DIR.glob("*.yml"))
    assert len(wf_files) == 2

    parsed_map = {}
    for wf in wf_files:
        doc = yaml.safe_load(wf.read_text(encoding="utf-8"))
        assert isinstance(doc, dict)
        assert "jobs" in doc
        parsed_map[wf.name] = doc

    deploy_wf = parsed_map["deploy-ecs-eval-gate.yml"]
    assert deploy_wf["permissions"]["id-token"] == "write"
    assert "eval-and-security-gate" in deploy_wf["jobs"]
    assert deploy_wf["jobs"]["deploy-fargate"]["needs"] == "eval-and-security-gate"
