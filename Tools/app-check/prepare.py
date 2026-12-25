"""Copies App/ to a folder, without the parts that talk to Calendar, Reminders, the vault and notifications.
Whole.swift stands in for those. Lines keep their numbers. Usage: prepare.py <App> <to>"""
import glob
import os
import re
import sys

app, to = sys.argv[1:3]
SKIP = {'Clock.swift', 'Notifications.swift'}
CUTS = {
    'Calendars.swift': ("/// Apple's Calendar. Google and Outlook", '// MARK: On the start screen'),
    'Reminders.swift': ('actor AppleReminders: ReminderSource {', '// MARK: Settings'),
    'Obsidian.swift': ("/// Reads and writes Dawnline's two notes.", '// MARK: Settings'),
}

os.makedirs(to, exist_ok=True)
for old in glob.glob(os.path.join(to, '*.swift')):
    os.remove(old)
for path in sorted(glob.glob(os.path.join(app, '*.swift')) + [f for part in ('Shared', 'Widgets') for f in glob.glob(os.path.join(app, '..', part, '*.swift'))]):
    name = os.path.basename(path)
    if name in SKIP:
        continue
    text = open(path).read()
    if name in CUTS:
        first, last = CUTS[name]
        start = text.index(first)
        end = text.index(last, start)
        text = text[:start] + '\n' * text.count('\n', start, end) + text[end:]
    # The widgets are a program of their own. Here they are checked together with the app, which can only start in one place.
    if name == 'DawnlineWidgets.swift':
        text = text.replace('@main\n', '\n')
    # These bring Foundation along on a Mac.
    text = text.replace('import AppIntents\n', 'import Foundation\n').replace('import AVFoundation\n', 'import Foundation\n')
    for module in ('EventKit', 'CoreMotion', 'SoundAnalysis', 'UserNotifications', 'UniformTypeIdentifiers', 'ActivityKit', 'WidgetKit'):
        text = text.replace(f'import {module}\n', '\n')
    text = text.replace(' as CFArray', '.withoutActuallyArray')
    text = text.replace('{ SentTransferredFile(try $0.write()) }', '{ (p: PackFile) in SentTransferredFile(try p.write()) }')
    # The macro behind @Entry only exists on a Mac.
    text = re.sub(r'@Entry var (\w+): ([^\n=]+?)\n', r'var \1: \2 { get { nil } set {} }\n', text)
    text = re.sub(r'@Entry var (\w+) = (true|false)\n', r'var \1: Bool { get { \2 } set {} }\n', text)
    text = re.sub(r'@Entry var (\w+) = ([A-Za-z.]+?)\.(\w+)\n', r'var \1: \2 { get { \2.\3 } set {} }\n', text)
    open(os.path.join(to, name), 'w').write(text)
