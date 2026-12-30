"""Build a portable, network-free dashboard for the CLI's JSON result."""
from pathlib import Path
import json


def write(path: Path, data: dict) -> None:
    """Embed all assets and escaped JSON so file:// works without a server."""
    if not data.get("datasets"):
        raise ValueError("报告至少需要一组测试数据")
    directory = Path(__file__).parent
    html = (directory / "template.html").read_text(encoding="utf-8")
    for suffix in ("css", "js"):
        source = (directory / f"report.{suffix}").read_text(encoding="utf-8")
        html = html.replace("{{" + suffix + "}}", source)
    # Prevent an arbitrary scenario name from closing the raw-text script tag.
    payload = json.dumps(data, ensure_ascii=False, allow_nan=False, separators=(",", ":"))
    html = html.replace("{{data}}", payload.replace("<", "\\u003c"))
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(html, encoding="utf-8")
