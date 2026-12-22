#!/usr/bin/env python3
"""Write the SideStore / AltStore source (sidestore.json) for one IPA.

    tool/sidestore_source.py <ipa> <tag> [--repo owner/name] [--notes docs/releases/<tag>.md] [-o sidestore.json]

Reads the version, build number, bundle id, minimum iOS and the privacy
strings from the IPA's own Info.plist, so the source never disagrees with
the file it points at. The first bold line of the release notes becomes
the version's summary. Used by .github/workflows/build_ios.yml and by
tool/release_ios.sh; needs only the Python standard library.
"""
import argparse
import datetime
import json
import os
import plistlib
import re
import zipfile


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument('ipa')
    ap.add_argument('tag')
    ap.add_argument('--repo', default='sora-grayscale/yomigoro')
    ap.add_argument('--notes', default=None,
                    help='release notes; default docs/releases/<tag>.md if it exists')
    ap.add_argument('-o', '--output', default='sidestore.json')
    args = ap.parse_args()

    with zipfile.ZipFile(args.ipa) as z:
        name = next(n for n in z.namelist()
                    if re.fullmatch(r'Payload/[^/]+\.app/Info\.plist', n))
        info = plistlib.loads(z.read(name))

    notes = args.notes or os.path.join('docs', 'releases', f'{args.tag}.md')
    text = open(notes, encoding='utf-8').read() if os.path.isfile(notes) else ''
    summary = re.search(r'^\*\*(.+?)\*\*$', text, re.M)

    repo, tag = args.repo, args.tag
    icon = f'https://raw.githubusercontent.com/{repo}/{tag}/doc/media/icon.png'
    source = {
        'name': 'よみごろ',
        'identifier': 'software.mdev.bookstracker.ja.source',
        'subtitle': '日本の本のための読書記録アプリ',
        'description': 'Openreads をもとにした読書記録アプリ。無料の Apple ID で入れる未署名の版です。',
        'iconURL': icon,
        'website': f'https://github.com/{repo}',
        'tintColor': '#1F3A5F',
        'apps': [{
            'name': 'よみごろ',
            'bundleIdentifier': info['CFBundleIdentifier'],
            'developerName': repo.split('/')[0],
            'subtitle': '積んだ本にも、読みごろがある。',
            'localizedDescription': '読了・読書中・積読・ほしい本をひとつの本棚に。NDL サーチで日本の本を探せます。広告もアカウント登録もありません。',
            'iconURL': icon,
            'tintColor': '#1F3A5F',
            'category': 'lifestyle',
            'appPermissions': {
                'entitlements': [],
                'privacy': {k: v for k, v in info.items()
                            if k.startswith('NS') and k.endswith('UsageDescription')},
            },
            'versions': [{
                'version': info['CFBundleShortVersionString'],
                'buildVersion': info['CFBundleVersion'],
                'date': datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
                'localizedDescription': summary.group(1) if summary else f'よみごろ {tag}',
                'downloadURL': f'https://github.com/{repo}/releases/download/{tag}/{os.path.basename(args.ipa)}',
                'size': os.path.getsize(args.ipa),
                'minOSVersion': info['MinimumOSVersion'],
            }],
        }],
    }
    with open(args.output, 'w', encoding='utf-8') as f:
        json.dump(source, f, ensure_ascii=False, indent=2)
        f.write('\n')
    print(f"{args.output}: {source['apps'][0]['bundleIdentifier']} "
          f"{info['CFBundleShortVersionString']} ({info['CFBundleVersion']}), "
          f"iOS {info['MinimumOSVersion']}+, {os.path.getsize(args.ipa)} bytes")


if __name__ == '__main__':
    main()
