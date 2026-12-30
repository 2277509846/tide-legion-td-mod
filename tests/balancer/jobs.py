"""Atomic per-match results keep interrupted runs resumable without accepting partial data."""
import gzip
import json
import os
import tempfile
from concurrent.futures import ThreadPoolExecutor, wait, FIRST_COMPLETED
from pathlib import Path
from time import monotonic

from .engine import digest, json_text, validate


def atomic(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
    try:
        os.replace(tmp.name, path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


def read(path, fingerprint=None, seed=None, waves=20):
    record = json.loads(gzip.decompress(path.read_bytes()))
    if fingerprint is not None:
        if record["key"] != fingerprint:
            raise ValueError(f"结果与当前测试配置不符 {path}")
        validate(record["match"], seed, waves)
    return record["match"]


class Batch:
    def __init__(self, folder, source, workers, cache=None):
        self.folder = folder
        self.source = source
        self.workers = workers
        self.cache = cache

    def one(self, job):
        label, seed, options = job
        key = digest(json_text([self.source.hash,self.source.engine,seed,options]).encode())
        dst = self.folder / (label + ".json.gz")
        cached = self.cache / (key + ".json.gz") if self.cache else None
        for path in (dst, cached):
            if path is not None and path.exists():
                read(path, key, seed, len(self.source.catalog["creep"]))
                if path != dst:
                    atomic(dst, path.read_bytes())
                return True
        match = self.source.trial(seed, **options)
        raw = gzip.compress(json_text({"key":key, "match":match}).encode(), compresslevel=3, mtime=0)
        atomic(dst, raw)
        if cached:
            atomic(cached, raw)
        return False

    def run(self, title, jobs):
        jobs = list(jobs)
        total = len(jobs)
        print(f"\n{title}  ·  {total} 局，{self.workers} 线程", flush=True)
        done = reused = 0
        start = last = monotonic()
        # Limit queued work. Ctrl+C only waits for active matches to finish.
        pending = {}
        queue = iter(jobs)
        pool = ThreadPoolExecutor(max_workers=self.workers)
        try:
            while done < total:
                while len(pending)<self.workers:
                    job = next(queue, None)
                    if job is None:
                        break
                    pending[pool.submit(self.one, job)] = job[0]
                finished, _ = wait(pending, timeout=.5, return_when=FIRST_COMPLETED)
                for task in finished:
                    label = pending.pop(task)
                    try:
                        reused += task.result()
                    except Exception as exc:
                        raise RuntimeError(f"{title} · {label} 模拟或数据校验失败\n{exc}") from exc
                    done += 1
                now = monotonic()
                if now-last >= 2 or done==total:
                    last = now
                    eta = (now-start)*(total-done)/max(1, done-reused)
                    hint = f"预计剩余 {eta:.0f} 秒" if done>reused and done<total else ""
                    print(f"\r  {done:>4}/{total}   {done*100/total:5.1f}%  "
                          f"已复用 {reused}  用时 {now-start:.1f} 秒  {hint}       ",
                          end="\n" if done==total else "",flush=True)
        finally:
            pool.shutdown(wait=True, cancel_futures=True)
        return [self.folder/(label+".json.gz") for label,_,_ in jobs]
