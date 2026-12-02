"""Use the existing Render service and its actual database; never create or replace either."""
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BASE = 'https://api.render.com/v1'


def api(path, method='GET', body=None):
    token = os.environ.get('RENDER_API_KEY')
    if not token:
        raise RuntimeError('RENDER_API_KEY is missing from repository secrets')
    request = urllib.request.Request(BASE + path, method=method,
        headers={'Authorization': 'Bearer ' + token, 'Accept': 'application/json', 'Content-Type': 'application/json'},
        data=None if body is None else json.dumps(body).encode())
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        # Do not print API bodies: environment-variable responses can contain credentials.
        raise RuntimeError(f'Render {method} {path.split("?")[0]} returned HTTP {error.code}') from None


def write_env(name, value):
    if not value or '\n' in value or '\r' in value:
        raise RuntimeError(f'Invalid or missing {name}')
    with open(os.environ['GITHUB_ENV'], 'a') as output:
        output.write(f'{name}={value}\n')


def locate():
    items = api('/services?name=strain-feed&limit=100')
    matches = [item['service'] for item in items if item.get('service', {}).get('name') == 'strain-feed']
    if len(matches) != 1:
        raise RuntimeError('Expected exactly one existing Render service named strain-feed')
    service = matches[0]
    expected_repo = 'https://github.com/' + os.environ['GITHUB_REPOSITORY']
    if service.get('repo', '').rstrip('/').removesuffix('.git').lower() != expected_repo.lower():
        raise RuntimeError('The Render service belongs to another repository')
    write_env('RENDER_SERVICE_ID', service['id'])
    details = api(f'/services/{service["id"]}')
    write_env('SERVER_URL', details.get('serviceDetails', {}).get('url') or service.get('serviceDetails', {}).get('url'))
    return service


def database():
    service = locate()
    variables = api(f'/services/{service["id"]}/env-vars?limit=100')
    values = {item['envVar']['key']: item['envVar'].get('value') for item in variables if 'envVar' in item}
    uri = values.get('DATABASE_URL')
    if not uri or not uri.startswith(('postgres://', 'postgresql://')):
        raise RuntimeError('DATABASE_URL was not found on the existing Render service')
    print('::add-mask::' + uri.replace('%', '%25').replace('\r', '%0D').replace('\n', '%0A'), flush=True)
    write_env('DATABASE_URL', uri)
    print('Production database selected from the existing strain-feed service; credentials masked.')


def deploy():
    service_id = os.environ['RENDER_SERVICE_ID']
    sha = os.environ['GITHUB_SHA']
    service = api(f'/services/{service_id}')
    if service.get('branch') != 'main' or service.get('rootDir') != 'server':
        api(f'/services/{service_id}', 'PATCH', {'branch': 'main', 'rootDir': 'server'})
    recent = api(f'/services/{service_id}/deploys?limit=20')
    active = next((item['deploy'] for item in recent if item.get('deploy', {}).get('commit', {}).get('id') == sha
                   and item['deploy'].get('status') not in {'canceled', 'build_failed', 'update_failed', 'pre_deploy_failed'}), None)
    if active is None:
        created = api(f'/services/{service_id}/deploys', 'POST', {'commitId': sha})
        active = created.get('deploy', created)
    deploy_id = active['id']
    previous = None
    for _ in range(60):
        response = api(f'/services/{service_id}/deploys/{deploy_id}')
        state = response.get('deploy', response)
        status = state.get('status')
        if status != previous:
            print('Render deploy status:', status, flush=True)
            previous = status
        if status == 'live':
            with urllib.request.urlopen(os.environ['SERVER_URL'].rstrip('/') + '/health', timeout=60) as response:
                health = json.load(response)
            if health.get('api', 0) < 10 or health.get('showcaseBadgeDragging') is not True or health.get('profileShowcase') is not True or health.get('postModeration') is not True or health.get('social') is not True:
                raise RuntimeError('Live backend has not enabled profile showcase')
            if health.get('sharedAI'):
                with urllib.request.urlopen(os.environ['SERVER_URL'].rstrip('/') + '/v2/ai/status', timeout=60) as response:
                    ai = json.load(response)
                if ai.get('available') is not True:
                    print('::notice::Available Gemini models: ' + ', '.join(ai.get('availableModels', [])))
                    raise RuntimeError('Shared AI provider or Gemini 3.8 Flash is unavailable; verify the Render AI configuration')
                print('::notice::Shared AI provider is configured; model ' + str(ai.get('model', 'unknown')))
            print('::notice::Backend with profile showcase is live; health endpoint confirms API 10.')
            return
        if status in {'canceled', 'build_failed', 'update_failed', 'pre_deploy_failed', 'deactivated'}:
            raise RuntimeError('Render deploy failed: ' + status)
        time.sleep(15)
    raise RuntimeError('Render deploy did not finish in time')


if __name__ == '__main__':
    try:
        {'locate': locate, 'database': database, 'deploy': deploy}[sys.argv[1]]()
    except Exception as error:
        # Print our safe operational errors, never HTTP response bodies or secrets.
        message = str(error) if isinstance(error, RuntimeError) else type(error).__name__
        print('::error::' + message, file=sys.stderr)
        sys.exit(1)
