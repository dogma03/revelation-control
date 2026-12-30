"""GitHub publication requests and local pacing. Never retry a mutating request."""
from contextlib import contextmanager
from datetime import datetime
from email.parser import Parser
import fcntl
import json
import math
import os
import re
import subprocess
import time

from manager.common import atomic


@contextmanager
def exclusive(path):
    """Reject a second publisher instead of queueing another stale plan."""
    path.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(path, os.O_CLOEXEC | os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    try:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise ValueError("Публикация из этого каталога уже выполняется.") from None
        yield
    finally:
        os.close(fd)


def date(timestamp):
    return datetime.fromtimestamp(timestamp).astimezone().strftime("%Y-%m-%d %H:%M:%S %z")


def retry_time(headers, failures, now):
    """GitHub sends seconds in Retry-After and epoch seconds in X-RateLimit-Reset."""
    candidates = []
    delay = headers.get("Retry-After", "").strip()
    if delay.isdecimal() and int(delay) > 0:
        candidates.append((now + int(delay), "Retry-After"))
    reset = headers.get("X-RateLimit-Reset", "").strip()
    if headers.get("X-RateLimit-Remaining", "").strip() == "0" and reset.isdecimal() and int(reset) > now:
        candidates.append((int(reset), "X-RateLimit-Reset"))
    if candidates:
        return max(candidates)
    # A previous limit was still active after 27 minutes. This is a cautious
    # local estimate, not a claim about when GitHub will lift a restriction.
    hours = min(24, 2 ** min(failures - 1, 5))
    return now + hours * 3600, "local"


class GitHub:
    def __init__(self, state_file):
        self.path = state_file
        if self.path.is_symlink():
            raise ValueError(f"Unexpected symlink {self.path}")
        self.state = json.loads(self.path.read_text()) if self.path.exists() else {}
        if (not isinstance(self.state, dict)
                or self.state.get("source", "local") not in ("local", "Retry-After", "X-RateLimit-Reset")
                or any(type(self.state.get(k, 0)) is not int or self.state.get(k, 0) < 0
                       for k in ("last_created", "retry_at", "failures"))):
            raise ValueError(f"Invalid publisher state {self.path}")

    def pause(self):
        until = self.state.get("retry_at", 0)
        seconds = math.ceil(until - time.time())
        if seconds <= 0:
            return ""
        source = self.state.get("source", "local")
        reason = ("GitHub не указал срок. Это локальная оценка." if source == "local" else
                  f"Срок из заголовка {source}.")
        return f"Следующая попытка с {date(until)} (через {seconds} с). {reason}"

    def created(self):
        self.state = {"last_created": math.ceil(time.time())}
        self.save()

    def save(self):
        # Do not store request/response contents, authorization or repo data.
        atomic(self.path, json.dumps(self.state, sort_keys=True) + "\n")

    def pace(self, interval):
        if "last_created" not in self.state:
            return
        delay = math.ceil(self.state["last_created"] + interval - time.time())
        if delay > 0:
            print(f"До следующего создания репозитория {delay} с.", flush=True)
            time.sleep(delay)

    def restricted(self, headers, endpoint, status):
        now = math.ceil(time.time())
        recent = now - self.state.get("retry_at", 0) < 86400
        failures = self.state.get("failures", 0) + 1 if recent else 1
        until, source = retry_time(headers, failures, now)
        self.state.update(retry_at=until, failures=failures, source=source)
        self.save()
        request = headers.get("X-GitHub-Request-Id", "")
        ref = f" ID {request}." if re.fullmatch(r"[A-Za-z0-9:-]+", request) else ""
        raise ValueError(f"GitHub ограничил запрос {endpoint} (HTTP {status}).{ref} "
                         f"Публикация остановлена. {self.pause()} Автоповтора нет.")

    def api(self, endpoint, *fields):
        """Read status and headers on this request, without a separate rate probe."""
        pause = self.pause()
        if pause:
            raise ValueError(pause)
        method = "POST" if fields else "GET"
        cmd = ["gh", "api", "--hostname", "github.com", "--include", "--method", method, endpoint, *fields]
        env = dict(os.environ, GH_HOST="github.com", GH_PROMPT_DISABLED="1", NO_COLOR="1")
        env.pop("GH_DEBUG", None)
        env.pop("GH_FORCE_TTY", None)
        reply = subprocess.run(cmd, env=env, text=True, capture_output=True, stdin=subprocess.DEVNULL)
        head, sep, body = reply.stdout.replace("\r\n", "\n").partition("\n\n")
        line, _, rest = head.partition("\n")
        status_line = re.match(r"HTTP/[\d.]+\s+(\d{3})\b", line) if sep else None
        headers = Parser().parsestr(rest) if status_line else {}
        status = int(status_line[1]) if status_line else 0
        try:
            data = json.loads(body if status_line else reply.stdout)
        except ValueError:
            data = None
        if reply.returncode or status >= 400:
            message = str(data.get("message", "")) if isinstance(data, dict) else ""
            detail = (message + "\n" + reply.stderr).lower()
            if not status:
                found = re.search(r"\bhttp\s+(\d{3})\b", detail)
                status = int(found[1]) if found else 0
            if (status == 429 or "secondary rate limit" in detail or "api rate limit exceeded" in detail
                    or "temporarily blocked from content creation" in detail
                    or (status == 403 and (headers.get("Retry-After") or headers.get("X-RateLimit-Remaining") == "0"))):
                self.restricted(headers, endpoint, status or 403)
            problem = message or f"Проверь gh auth status --hostname github.com и права на {endpoint}"
            raise ValueError(f"GitHub {endpoint} (HTTP {status or '?'}) — {problem[:500]}")
        if status != (201 if fields else 200) or not isinstance(data, dict):
            raise ValueError(f"Неожиданный ответ GitHub для {endpoint}. Проверь репозиторий перед повтором.")
        return data

    def create(self, name, visibility):
        owner, repo = name.split("/")
        # Never POST to /user/repos for a different personal account.
        identity = self.api("user").get("login", "")
        if not identity:
            raise ValueError("Could not confirm the active GitHub login")
        if identity.casefold() == owner.casefold():
            endpoint = "user/repos"
        else:
            org = self.api(f"orgs/{owner}")
            if org.get("login", "").casefold() != owner.casefold():
                raise ValueError(f"Unexpected GitHub organization {owner}")
            endpoint = f"orgs/{owner}/repos"
        data = self.api(endpoint, "--raw-field", f"name={repo}",
                        "--field", "private=" + ("true" if visibility == "private" else "false"))
        # A subsequent local failure must not erase the creation timestamp.
        self.created()
        verify_repository(data, name, visibility)


def verify_repository(data, name, visibility):
    if data.get("full_name", "").casefold() != name.casefold():
        raise ValueError(f"Unexpected GitHub repository for {name}")
    if data.get("visibility") != visibility or data.get("private") is not (visibility == "private"):
        raise ValueError(f"Different visibility on {name}")


def git_url(name):
    protocol = subprocess.check_output(
        ["gh", "config", "get", "git_protocol", "--host", "github.com"], text=True).strip()
    if protocol not in ("ssh", "https"):
        raise ValueError("Expected ssh or https from gh config get git_protocol")
    prefix = "git@github.com:" if protocol == "ssh" else "https://github.com/"
    return f"{prefix}{name}.git"
