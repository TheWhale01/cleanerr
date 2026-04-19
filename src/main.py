import os
import shutil
from pathlib import Path
from transmission_rpc import Client
from transmission_rpc.torrent import Torrent
from urllib.parse import ParseResult, urlparse
from datetime import datetime, timedelta, timezone

DOWNLOAD_DIR: str = os.getenv('DOWNLOAD_DIR', '~/Downloads')
TRANSMISSION_USERNAME: str = os.getenv('USER', 'transmission')
TRANSMISSION_PASSWORD: str = os.getenv('PASS', 'transmission')
IGNORED_DIRECTORIES: list[str] = os.getenv('IGNORED_DIRECTORIES', '').split(';')
TRANSMISSION_URL: ParseResult = urlparse(os.getenv('TRANSMISSION_URL', 'http://127.0.0.1:9091'))

def get_directories() -> list[str]:
    dirs: list[str] = []
    for dir in os.listdir(DOWNLOAD_DIR):
        if dir not in IGNORED_DIRECTORIES:
            dirs.append(os.path.join(DOWNLOAD_DIR, dir))
    return dirs

def get_hardlinks_nb(path: str) -> int:
    if os.path.isfile(path):
        return os.stat(path).st_nlink
    max: int = 0
    for file in Path(path).rglob('*'):
        nb_links: int = os.stat(file).st_nlink
        if os.stat(file).st_nlink > max:
            max = nb_links
    return max

def get_torrent_id(name: str, torrents: list[Torrent]) -> int | None:
    for torrent in torrents:
        if torrent.name == name:
            return torrent.id
    return None

def remove_path(path: str) -> None:
    if os.path.isfile(path):
        try:
            os.remove(path)
            print(f"Removed file {path}")
        except Exception as e:
            print(f"Could not remove {path}. Error: {e}.")
    elif os.path.isdir(path):
        try:
            shutil.rmtree(path)
            print(f"Removed folder {path}")
        except Exception as e:
            print(f"Could not remove {path}. Error: {e}.")
    else:
        print(f"Item not accessible at {path}. Please check permissions.")

def main():
    client: Client = Client(
        host=(TRANSMISSION_URL.hostname or '127.0.0.1'),
        port=(TRANSMISSION_URL.port or 9091),
        username=TRANSMISSION_USERNAME,
        password=TRANSMISSION_PASSWORD
    )
    now: datetime = datetime.now(timezone.utc)
    torrents: list[Torrent] = client.get_torrents()
    dirs: list[str] = get_directories()
    for dir in dirs:
        for file in os.listdir(dir):
            torrent_id: int | None = get_torrent_id(file, torrents)
            file = os.path.join(dir, file)
            if torrent_id is None:
                remove_path(file)
                continue
            nb_hardlinks: int = get_hardlinks_nb(file)
            torrent: Torrent = client.get_torrent(torrent_id, ["addedDate", "status"])
            if (nb_hardlinks == 1 and (now - torrent.added_date > timedelta(days=8)) and torrent.status == 'seeding'):
                print(f"Removing torrent: {file}")
                client.remove_torrent(torrent_id, delete_data=True)

if __name__ == '__main__':
    main()
