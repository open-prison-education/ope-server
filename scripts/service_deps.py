"""
Service dependency map for OPE Server.

Shared by setup.py (wizard) and rebuild_compose.py (compose generator).
Dependencies are derived from `depends_on` and `links` in each service's
docker-compose-include.yml.
"""
import secrets as _secrets
import uuid
import socket
import subprocess

CORE_SERVICES = ["ope-gateway", "ope-dns"]

# Logical compose service name -> repository directory. Canvas-owned
# support services live under ope-canvas/services/.
SERVICE_DIRS = {
    "ope-canvas-rce": "ope-canvas/services/rce",
    "ope-canvas-mathman": "ope-canvas/services/mathman",
    "ope-canvas-postgres": "ope-canvas/services/postgresql",
    "ope-canvas-redis": "ope-canvas/services/redis",
    "ope-smc-pot-provider": "ope-smc",
}


def service_dir_name(service_name):
    return SERVICE_DIRS.get(service_name, service_name)


# Sidecar service -> the service whose compose fragment already defines it.
# When the parent is deployed, the sidecar is not processed a second time.
SIDECAR_PARENTS = {
    "ope-canvas-rce": "ope-canvas",
    "ope-canvas-mathman": "ope-canvas",
    "ope-canvas-postgres": "ope-canvas",
    "ope-canvas-redis": "ope-canvas",
    "ope-smc-pot-provider": "ope-smc",
}

# Maps each user-selectable service to the full list of services it requires.
# Core services are implicitly included for every deployment.
SERVICE_DEPS = {
    "ope-canvas": [
        "ope-gateway", "ope-dns", "ope-canvas-redis", "ope-canvas-postgres",
        "ope-canvas-rce", "ope-canvas-mathman",
    ],
    "ope-canvas-rce": ["ope-dns"],
    "ope-canvas-mathman": ["ope-gateway", "ope-dns", "ope-canvas-redis"],
    "ope-smc": ["ope-canvas", "ope-smc-pot-provider"],
    "ope-smc-pot-provider": [],
    "ope-kalite": ["ope-gateway", "ope-dns"],
    "ope-codecombat": ["ope-gateway", "ope-dns"],
    "ope-fog": ["ope-gateway", "ope-dns"],
    "ope-gcf": ["ope-gateway", "ope-dns"],
    "ope-freecodecamp": ["ope-gateway", "ope-dns"],
    "ope-jsbin": ["ope-gateway", "ope-dns"],
    "ope-git": ["ope-gateway", "ope-dns"],
    "ope-rachel": ["ope-gateway", "ope-dns"],
    "ope-websites": ["ope-gateway", "ope-dns"],
    "ope-dl": ["ope-gateway", "ope-dns"],
    "ope-ntp": [],
    "ope-letsencrypt": [],
    "ope-canvas-redis": ["ope-gateway", "ope-dns"],
    "ope-canvas-postgres": ["ope-gateway", "ope-dns"],
    "ope-penpot": ["ope-gateway", "ope-dns"],
    "ope-monitoring": ["ope-gateway", "ope-dns"],
}

# Services shown in the setup wizard, grouped by category.
# Only these are presented to the user for selection; dependencies and core
# services are resolved automatically.
SERVICE_CATALOG = [
    {
        "group": "Canvas LMS",
        "services": [
            {
                "name": "ope-canvas",
                "description": "Canvas LMS",
                "extra_deps_label": "+ canvas-postgres, canvas-redis, canvas-rce, canvas-mathman",
            },
        ],
    },
    {
        "group": "Student Management",
        "services": [
            {
                "name": "ope-smc",
                "description": "Student Management Console (SMC)",
                "extra_deps_label": "+ ope-canvas, smc-pot-provider",
            },
        ],
    },
    {
        "group": "Educational Content",
        "services": [
            {"name": "ope-kalite", "description": "Khan Academy Lite"},
            {"name": "ope-gcf", "description": "GCFLearnFree"},
            {"name": "ope-freecodecamp", "description": "freeCodeCamp"},
            {"name": "ope-codecombat", "description": "CodeCombat"},
            {"name": "ope-rachel", "description": "RACHEL"},
        ],
    },
    {
        "group": "Downloads",
        "services": [
            {"name": "ope-dl", "description": "Download site (apps and docker images)"},
        ],
    },
    {
        "group": "Developer Tools",
        "services": [
            {"name": "ope-jsbin", "description": "JS Bin"},
            {"name": "ope-git", "description": "Git Server (GitLab)"},
            {"name": "ope-penpot", "description": "PenPot"},
        ],
    },
    {
        "group": "Infrastructure",
        "services": [
            {"name": "ope-ntp", "description": "NTP Time Server"},
            {"name": "ope-letsencrypt", "description": "Let's Encrypt SSL"},
            {"name": "ope-fog", "description": "FOG Imaging"},
            {"name": "ope-websites", "description": "OSN Approved Websites"},
            {
                "name": "ope-monitoring",
                "description": "Monitoring & Analytics (Grafana + Prometheus + Loki)",
            },
        ],
    },
]


def resolve_services(selected):
    """Return the full de-duplicated set of services including all transitive
    dependencies and core services, given a list of user-selected service names."""
    resolved = set(CORE_SERVICES)
    queue = list(selected)
    while queue:
        svc = queue.pop()
        if svc in resolved:
            continue
        resolved.add(svc)
        for dep in SERVICE_DEPS.get(svc, []):
            if dep not in resolved:
                queue.append(dep)
    return resolved

# Helper functions used in setup.py and rebuild_compose.py
def detect_ip():
    """Auto-detect the local IP address."""
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("10.255.255.255", 0))
        return s.getsockname()[0]
    except Exception:
        try:
            out = subprocess.check_output(["hostname", "-i"])
            return out.decode().strip()
        except Exception:
            return ""
    finally:
        s.close()


def generate_secret():
    return str(uuid.uuid4()) + "000"


def generate_secret_32():
    return (str(uuid.uuid4()) + "000")[:32]


def generate_secret_64():
    return _secrets.token_hex(32)


def generate_penpot_secret():
    """Generate a 512-bit URL-safe base64 secret key for Penpot."""
    return _secrets.token_urlsafe(64)
