#!/usr/bin/env python3
"""Plot retained diagnostic RSS observations; no throughput comparison."""
from pathlib import Path
import json
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

HERE = Path(__file__).resolve().parent

def rows(path):
    return [json.loads(x) for x in path.read_text().splitlines()]

plt.rcParams.update({'font.family': 'DejaVu Sans', 'font.size': 10,
                     'axes.spines.top': False, 'axes.spines.right': False})
fig, axes = plt.subplots(1, 2, figsize=(13.6, 6.2), sharey=True)
blue, orange, green = '#2468a2', '#c66a21', '#20826b'
for folder, label, color in [
    (HERE.parent / 'lifecycle-bounded', '90 transitions completed', blue),
    (HERE / 'four-cycle-attempt', '180 intended; stopped after 95', orange),
]:
    data = rows(folder / 'process-rss.jsonl')
    times = [r['elapsed_seconds'] for r in data]
    values = [int(r['VmRSS'].split()[0]) / 1024 for r in data]
    axes[0].plot(times, values, color=color, linewidth=1.8, label=label)
    transitions = rows(folder / 'transitions.jsonl')
    for phase in transitions:
        if phase['scene'] == 'stress':
            sample = min(data, key=lambda r: abs(r['unix_time'] - phase['unix_time']))
            axes[0].scatter(sample['elapsed_seconds'], int(sample['VmRSS'].split()[0]) / 1024,
                            marker='^', color=color, s=45, zorder=5)
axes[0].axhline(2_000_000 / 1024, color='#777777', linestyle=':', linewidth=1)
axes[0].text(5, 2_000_000 / 1024 + 30, '2,000,000 kB monitoring budget', color='#555555', fontsize=9)
axes[0].set_title('All 45 scenes, repeated in catalogue order', loc='left', weight='bold')
axes[0].set_xlabel('Process elapsed time (seconds)')
axes[0].set_ylabel('Process resident memory (MiB)')
axes[0].set_xlim(0, 140)
axes[0].legend(loc='lower right', frameon=False)
axes[0].text(5, 1740, 'Triangles mark completed Stress visits.\nThe longer attempt stopped during its third Stress visit.', fontsize=9, color='#444444')

summary = json.loads((HERE / 'summary.json').read_text())
for key, label, color in [('native-pairs', 'Native Vulkan / llvmpipe', blue),
                          ('headless-pairs', 'Headless control', green)]:
    phases = summary['runs'][key]['phases']
    stress = [r for r in phases if r['scene'] == 'stress']
    axes[1].plot(range(1, len(stress)+1), [r['rss_kB']/1024 for r in stress],
                 color=color, marker='o', markersize=4, linewidth=1.8, label=label)
    free = [r for r in phases if r['scene'] == 'after_free'][0]
    axes[1].scatter(9, free['rss_kB']/1024, color=color, marker='x', s=70, linewidths=2)
axes[1].set_title('Focused Scientific / Stress reconstruction', loc='left', weight='bold')
axes[1].set_xlabel('Completed Stress visit (× = after freeing Main)')
axes[1].set_xticks(list(range(1, 10)), ['1', '2', '3', '4', '5', '6', '7', '8', 'free'])
axes[1].set_xlim(0.6, 9.5)
axes[1].legend(loc='center right', frameon=False)
for ax in axes:
    ax.set_ylim(0, 2100)
    ax.grid(axis='y', color='#d9dfe5', linewidth=0.7)
    ax.set_axisbelow(True)
fig.suptitle('Native process memory remains high after scene cleanup', x=0.08, ha='left', fontsize=16, weight='bold')
fig.text(0.08, 0.93, 'Independent diagnostic processes with the same application bytes; no cache changes.', color='#444444')
fig.text(0.08, 0.025, 'Linux /proc kB converted to MiB. Native window request: 800×600; software Vulkan Forward+.\nThese observations do not identify a leak or establish physical-GPU performance. Full-scene plateau remains unobserved.', fontsize=9, color='#444444')
fig.tight_layout(rect=(0.035, 0.08, 1, 0.89))
fig.savefig(HERE / 'memory-observations.png', dpi=150)
