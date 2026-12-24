"""What the build does with the results of the screen tests.

test_results.py again <results> <chosen>   the failed ones of the chosen tests, as arguments for another try
test_results.py save <folder> <results>... the pictures of every try, and the films worth keeping
"""
import json, os, subprocess, sys

# Films are large, so only the animations and the tests that failed keep theirs.
FILMED = ('testMotion', 'testFolders', 'testThrowingAway', 'testFinishedOnes', 'testAListThatRemoves')


def xcresult(*arguments):
    return subprocess.run(['xcrun', 'xcresulttool', *arguments], stdout=subprocess.PIPE, text=True, check=True).stdout


def failed(results):
    names = set()

    def look(node):
        if node.get('nodeType') == 'Test Case' and node.get('result') == 'Failed':
            names.add(node['name'].split('(')[0])
        for child in node.get('children', []):
            look(child)
    for node in json.loads(xcresult('get', 'test-results', 'tests', '--path', results))['testNodes']:
        look(node)
    return names


def again(results, chosen):
    screens = {line.rsplit('/', 1)[-1]: line for line in open(chosen).read().split() if '/' in line}
    # Whatever is no screen test is one of the app tests. Those take seconds, so all of them run again.
    return sorted({screens.get(name, '-only-testing:DawnlineTests') for name in failed(results)})


def save(folder, tries):
    os.makedirs(folder, exist_ok=True)
    kept, everything = set(), []
    for number, results in enumerate(tries, 1):
        if not os.path.isdir(results):
            continue
        try:
            names = failed(results)
        except (subprocess.CalledProcessError, ValueError, KeyError) as problem:
            print('Could not read which tests failed:', problem)
            names = set()
        kept |= names
        print(f'Try {number}, failed:', sorted(names))
        os.makedirs(f'Try{number}', exist_ok=True)
        xcresult('export', 'attachments', '--path', results, '--output-path', f'Try{number}')
        for test in json.load(open(f'Try{number}/manifest.json')):
            items = test['attachments']
            wanted = any(name in test['testIdentifier'] for name in (*FILMED, *kept))
            wanted = wanted or any(item.get('isAssociatedWithFailure') or item['suggestedHumanReadableName'].startswith('App UI hierarchy') for item in items)
            for item in items:
                name = item['exportedFileName']
                if os.path.exists(f'Try{number}/{name}') and (wanted or not name.endswith('.mp4')):
                    os.rename(f'Try{number}/{name}', f'{folder}/{name}')
            everything.append(test)
    if everything:
        json.dump(everything, open(f'{folder}/manifest.json', 'w'))


if __name__ == '__main__':
    if sys.argv[1] == 'again':
        print('\n'.join(again(*sys.argv[2:4])))
    else:
        save(sys.argv[2], sys.argv[3:])
