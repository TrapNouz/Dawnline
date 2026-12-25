"""Writes down, again and again, what the app's main thread is busy with, and which programs keep the Mac busy. Only for looking into a standstill."""
import os, re, subprocess, sys, time

out = open(sys.argv[1], 'w', buffering=1)


def run(*command, seconds=20):
    try:
        done = subprocess.run(command, capture_output=True, text=True, timeout=seconds)
        return done.stdout or done.stderr
    except subprocess.TimeoutExpired:
        return ''


turn = 0
while True:
    found = [p for p in run('pgrep', '-x', 'Dawnline').split() if p.isdigit()]
    if not found:
        time.sleep(0.3)
        continue
    turn += 1
    path = f'/tmp/watch{turn}.txt'
    begin = time.strftime('%H:%M:%S', time.gmtime())
    said = run('sample', found[-1], '1', '25', '-mayDie', '-file', path)
    out.write(f'== {begin} to {time.strftime("%H:%M:%S", time.gmtime())} pid {found[-1]}\n')
    if not os.path.exists(path):
        out.write('   nothing: ' + said[:200].replace('\n', ' ') + '\n')
        time.sleep(1)
        continue
    text = open(path).read()
    os.remove(path)
    block = re.search(r'^    (\d+) Thread_\w+ +DispatchQueue_1: com.apple.main-thread.*?(?=^    \d+ Thread_|^Total number)', text, re.S | re.M)
    if block:
        total = int(block[1])
        for line in block[0].splitlines():
            count = re.search(r'(\d+) ', line)
            # Only what it spends a good part of its time in.
            if count and int(count[1]) >= total * 0.4:
                out.write(re.sub(r'\s+\[0x[0-9a-f,x]+\]|\s+\(in ([^)]*)\)', r' <\1>', line)[:220].rstrip() + '\n')
    busy = run('ps', '-Ao', 'pcpu,rss,comm', '-r').splitlines()[1:7]
    out.write('   busy: ' + ' | '.join(re.sub(r'\S*/', '', b.strip()) for b in busy) + '\n')
