"""What the build does with the results of the screen tests.

test_results.py again <results> <chosen>      the chosen tests that need another try, as arguments. Nothing when too many failed.
test_results.py complete <chosen> <results>...  fails unless every chosen test passed in one of the tries
test_results.py save <folder> <results>...    the pictures of every try, and the films worth keeping
"""
import json, os, subprocess, sys

# Films are large, so only the animations and the tests that failed keep theirs.
FILMED = ('testMotion', 'testFolders', 'testThrowingAway', 'testFinishedOnes', 'testAListThatRemoves')


def xcresult(*arguments):
    return subprocess.run(['xcrun', 'xcresulttool', *arguments], stdout=subprocess.PIPE, text=True, check=True).stdout


# More than this many failed tests are no accident.
MOST = 3
APP = '-only-testing:DawnlineTests'


def outcomes(results):
    """The name of each test, and how it ended."""
    found = {}

    def look(node):
        if node.get('nodeType') == 'Test Case':
            found[node['name'].split('(')[0]] = node.get('result')
        for child in node.get('children', []):
            look(child)
    for node in json.loads(xcresult('get', 'test-results', 'tests', '--path', results))['testNodes']:
        look(node)
    return found


def failed(results):
    return {name for name, result in outcomes(results).items() if result == 'Failed'}


def missing(chosen, *tries):
    """The chosen tests that passed in none of the tries. They failed, or never ran: on a busy Mac the tool can give up before the first test."""
    lines = open(chosen).read().split()
    screens = {line.rsplit('/', 1)[-1]: line for line in lines if '/' in line}
    ends = [outcomes(results) for results in tries if os.path.isdir(results)]
    left = {line for name, line in screens.items() if not any(end.get(name) == 'Passed' for end in ends)}
    # The app tests take seconds, so they always run together. The last try has the last word.
    apps = [{result for name, result in end.items() if name not in screens} - {None} for end in ends]
    apps = [results for results in apps if results]
    if APP in lines and (not apps or 'Failed' in apps[-1]):
        left.add(APP)
    return sorted(left)


def again(results, chosen):
    left, ends = missing(chosen, results), outcomes(results)
    names = {line.rsplit('/', 1)[-1] for line in open(chosen).read().split()}
    # When nothing passed and no chosen test even failed, it was the tool that broke down. Then all of them deserve another try.
    ran = 'Passed' in ends.values() or any(name in names for name in ends)
    return left if len(left) <= MOST or not ran else []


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
    elif sys.argv[1] == 'complete':
        left = missing(*sys.argv[2:])
        print('Every chosen test passed.' if not left else 'These never passed: ' + ' '.join(line.rsplit('/', 1)[-1].rsplit(':', 1)[-1] for line in left))
        sys.exit(1 if left else 0)
    else:
        save(sys.argv[2], sys.argv[3:])
