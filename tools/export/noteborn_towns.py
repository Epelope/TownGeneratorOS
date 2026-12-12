"""Make Noteborn's town plans with TownGeneratorOS instead of the online Watabou generator.

Reads the map pipeline's settlements (N:/styletest/scripts/watabou_towns.py decides each town's
settings from its tier, port, river and so on), generates every town locally in one Node run, and
writes them in Watabou's JSON layout to <DATA>/towngen/<id>.json. With `fit`, it then runs the
pipeline's own fit step on them and writes separate outputs, so the Watabou results stay untouched:
  <DATA>/plans_towngen.geojson, plan_labels_towngen.geojson, settlement_footprints_towngen.geojson

Usage (MAP=full for the whole map, as in the pipeline):
  python -I tools/export/noteborn_towns.py [export] [fit] [--force]
Needs the exporter built first: haxe tools/export/build.hxml
"""
import json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
PIPELINE = os.environ.get('NOTEBORN_SCRIPTS', 'N:/styletest/scripts')
sys.path.insert(0, PIPELINE)
import watabou_towns as wt          # noqa: E402  (loads the map's land, roads and rivers)

OUT_DIR = wt.D + 'towngen/'


def job_for(f, i):
    """TownGeneratorOS settings for one settlement, from the pipeline's own Watabou settings."""
    c, tier, q = wt.settings(f, i)
    p = f['properties']
    return {
        'out': OUT_DIR + p['id'] + '.json',
        'size': max(6, q['size']),
        'seed': q['seed'],
        'citadel': q['citadel'],
        'plaza': q['plaza'],
        'walls': q['walls'],
        'inner_wall': q['urban_castle'],     # capitals get the inner ring around the old core
        'coast': q['coast'],
        'river': q['river'],
    }


def export(force=False):
    os.makedirs(OUT_DIR, exist_ok=True)
    jobs = [job_for(f, i) for i, f in enumerate(wt.J('settlements'))]
    todo = [j for j in jobs if force or not os.path.exists(j['out'])]
    if not todo:
        print('export: all', len(jobs), 'towns cached in', OUT_DIR)
        return
    jf = OUT_DIR + '_jobs.json'
    json.dump(todo, open(jf, 'w'), indent=1)
    exe = os.path.join(HERE, 'towngen-export.js')
    if not os.path.exists(os.path.join(HERE, 'bin', 'towngen-core.js')):
        sys.exit('exporter not built: run  haxe tools/export/build.hxml  from the repo root')
    r = subprocess.run(['node', exe, '--jobs', jf])
    print(f'export: {len(todo)} towns -> {OUT_DIR}' + ('' if r.returncode == 0 else '  (some failed, see above)'))


def fit():
    wt.WD = OUT_DIR
    wt.OUT.clear(); wt.LAB.clear(); wt.FOOT.clear()
    for i, f in enumerate(wt.J('settlements')):
        try:
            wt.fit_one(f, i)
        except Exception as e:
            print('FIT FAILED', f['properties']['id'], e)
    D = wt.D
    json.dump({'type': 'FeatureCollection', 'features': wt.OUT}, open(D + 'plans_towngen.geojson', 'w'))
    json.dump({'type': 'FeatureCollection', 'features': wt.LAB}, open(D + 'plan_labels_towngen.geojson', 'w'))
    json.dump({'type': 'FeatureCollection', 'features': [{'type': 'Feature', 'properties': {},
               'geometry': wt.mapping(wt.unary_union(wt.FOOT))}]},
              open(D + 'settlement_footprints_towngen.geojson', 'w'))
    print('fit: features', len(wt.OUT), '->', D + 'plans_towngen.geojson')


if __name__ == '__main__':
    args = sys.argv[1:]
    steps = [a for a in args if not a.startswith('--')] or ['export', 'fit']
    if 'export' in steps:
        export(force='--force' in args)
    if 'fit' in steps:
        fit()
