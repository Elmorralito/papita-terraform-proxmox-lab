"""Apache Superset configuration for Piggies VetPharma Track (/bi subpath)."""

from __future__ import annotations

import os
from celery.schedules import crontab

# ---- Subpath & Reverse Proxy (Envoy Gateway /bi/* -> 172.16.20.12:8088) ----
SUPERSET_APP_ROOT = os.environ.get("SUPERSET_APP_ROOT", "/bi")
APPLICATION_ROOT = SUPERSET_APP_ROOT
STATIC_ASSETS_PREFIX = SUPERSET_APP_ROOT
ENABLE_PROXY_FIX = True
PROXY_FIX_CONFIG = {"x_for": 1, "x_proto": 1, "x_host": 1, "x_port": 1, "x_prefix": 1}

# ---- Metadata Database (misc-core-postgres 172.16.20.10:5432/superset_meta) ----
SQLALCHEMY_DATABASE_URI = os.environ["SUPERSET_METADATA_DB_URI"]
SECRET_KEY = os.environ["SUPERSET_SECRET_KEY"]

# ---- Feature Flags: Embedded SDK, RLS, Jinja Templating, Drill-down & Alerts ----
FEATURE_FLAGS = {
    "EMBEDDED_SUPERSET": True,
    "ROW_LEVEL_SECURITY": True,
    "ENABLE_TEMPLATE_PROCESSING": True,
    "DASHBOARD_NATIVE_FILTERS": True,
    "DASHBOARD_CROSS_FILTERS": True,
    "DRILL_TO_DETAIL": True,
    "DRILL_BY": True,
    "ALERT_REPORTS": True,
    "HORIZONTAL_FILTER_BAR": True,
}

# ---- Guest Token (Embedded SDK) ----
GUEST_ROLE_NAME = "Gamma"
GUEST_TOKEN_JWT_SECRET = os.environ["SUPERSET_GUEST_TOKEN_JWT_SECRET"]
GUEST_TOKEN_JWT_ALGO = "HS256"
GUEST_TOKEN_HEADER_NAME = "X-GuestToken"
GUEST_TOKEN_JWT_EXP_SECONDS = 300  # 5 minutes; auto-refreshed by Next.js fetchGuestToken
GUEST_TOKEN_JWT_AUDIENCE = "piggies-superset"

# ---- Bilingual Localization (en_US / es_LATAM) ----
BABEL_DEFAULT_LOCALE = "es"
LANGUAGES = {
    "en": {"flag": "us", "name": "English"},
    "es": {"flag": "co", "name": "Español"},
}

# ---- Iframe & CSP Headers (Gap 1 Fix: allow same-origin + lab/public Piggies origins) ----
TALISMAN_ENABLED = True
ALLOWED_FRAME_ANCESTORS = [
    "'self'",
    "https://piggies.agroinversionesrbsas.com",
    "https://piggies.lab.papita",
    "http://piggies.lab.papita",
    "https://piggies-preprod.tailnet.example.ts.net",
    "http://localhost:3000",
    "http://127.0.0.1:3000",
]
TALISMAN_CONFIG = {
    "content_security_policy": {
        "base-uri": ["'self'"],
        "default-src": ["'self'"],
        "img-src": ["'self'", "blob:", "data:"],
        "worker-src": ["'self'", "blob:"],
        "connect-src": ["'self'"],
        "script-src": ["'self'", "'unsafe-inline'", "'unsafe-eval'"],
        "style-src": ["'self'", "'unsafe-inline'", "https://fonts.googleapis.com"],
        "font-src": ["'self'", "https://fonts.gstatic.com", "data:"],
        "frame-ancestors": ALLOWED_FRAME_ANCESTORS,
    },
    # CSP frame-ancestors is authoritative for embed; disable legacy X-Frame-Options.
    "frame_options": False,
    "force_https": False,
}

# Rely on CSP frame-ancestors (TALISMAN_CONFIG) for embed allowlisting.
# Do not set X-Frame-Options: SAMEORIGIN — it blocks cross-origin iframe embeds
# (e.g. localhost:3000 → lab /bi) even when frame-ancestors permits them.
HTTP_HEADERS: dict[str, str] = {}

# ---- Session / Cookie settings for same-origin /bi/* embedding ----
SESSION_COOKIE_SAMESITE = "Lax"
SESSION_COOKIE_SECURE = os.environ.get("SUPERSET_COOKIE_SECURE", "true").lower() == "true"
SESSION_COOKIE_HTTPONLY = True
WTF_CSRF_ENABLED = True
WTF_CSRF_EXEMPT_LIST = [
    "superset.views.core.log",
    "superset.charts.data.api.data",
    "superset.security.api.guest_token",
]

# ---- Redis Cache & Celery Async Workers ----
REDIS_HOST = os.environ.get("REDIS_HOST", "redis")
REDIS_PORT = int(os.environ.get("REDIS_PORT", "6379"))

CACHE_CONFIG = {
    "CACHE_TYPE": "RedisCache",
    "CACHE_DEFAULT_TIMEOUT": 300,
    "CACHE_KEY_PREFIX": "superset_cache_",
    "CACHE_REDIS_HOST": REDIS_HOST,
    "CACHE_REDIS_PORT": REDIS_PORT,
    "CACHE_REDIS_DB": 1,
}
DATA_CACHE_CONFIG = {**CACHE_CONFIG, "CACHE_KEY_PREFIX": "superset_data_", "CACHE_REDIS_DB": 2}
FILTER_STATE_CACHE_CONFIG = {**CACHE_CONFIG, "CACHE_KEY_PREFIX": "superset_filter_", "CACHE_REDIS_DB": 3}
EXPLORE_FORM_DATA_CACHE_CONFIG = {**CACHE_CONFIG, "CACHE_KEY_PREFIX": "superset_explore_", "CACHE_REDIS_DB": 4}


class CeleryConfig:
    broker_url = f"redis://{REDIS_HOST}:{REDIS_PORT}/0"
    imports = ("superset.sql_lab", "superset.tasks.scheduler")
    result_backend = f"redis://{REDIS_HOST}:{REDIS_PORT}/0"
    worker_prefetch_multiplier = 1
    task_acks_late = True
    beat_schedule = {
        "reports.scheduler": {
            "task": "reports.scheduler",
            "schedule": crontab(minute="*", hour="*"),
        },
        "reports.prune_log": {
            "task": "reports.prune_log",
            "schedule": crontab(minute=10, hour=0),
        },
    }


CELERY_CONFIG = CeleryConfig

# ---- Headless Chromium PDF & Screenshot Export (Native kernel sandbox in QEMU VM 235) ----
WEBDRIVER_TYPE = "chrome"
WEBDRIVER_BASEURL = f"http://superset:8088{SUPERSET_APP_ROOT}"
WEBDRIVER_BASEURL_USER_FRIENDLY = os.environ.get(
    "SUPERSET_PUBLIC_BASEURL",
    "https://piggies.agroinversionesrbsas.com/bi",
)
WEBDRIVER_OPTION_ARGS = [
    "--headless=new",
    "--disable-gpu",
    "--disable-dev-shm-usage",
    "--window-size=1600,1200",
]
