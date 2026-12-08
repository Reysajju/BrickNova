# BrickNova bot-sim QA report

Engine: real `World` simulation at 60 Hz, real paddle tracking with skill noise (aim error + reaction delay).
Runs per level and bot: 4; time cap 240.0s/run.

## Win probability by family and bot (calibration sample)

| Family | Levels | Weak win% | Medium win% | Strong win% | Avg win time (s) | Avg balls lost |
|---|---|---|---|---|---|---|
| Nova | 30 | 16.7 | 86.7 | 100.0 | 77.7 | 3.87 |
| Qila | 30 | 0.0 | 26.7 | 100.0 | 97.7 | 5.87 |
| Jazeera | 30 | 0.0 | 23.3 | 96.7 | 103.1 | 6.27 |
| Bazaar | 30 | 3.3 | 73.3 | 96.7 | 130.9 | 5.07 |
| Sahra | 30 | 46.7 | 96.7 | 100.0 | 101.5 | 3.13 |

## Pool rating distribution

- Levels: 2398
- Rating L min / median / max: 600 / 844 / 1848
- L 1000-1199: 304 levels
- L 1200-1399: 156 levels
- L 1400-1599: 99 levels
- L 1600-1799: 98 levels
- L 1800-1999: 5 levels
- L 600-799: 975 levels
- L 800-999: 761 levels
- Sahra: 490 levels
- Nova: 430 levels
- Bazaar: 468 levels
- Jazeera: 470 levels
- Qila: 540 levels

## Player simulation (QA checklist)

Virtual players (weak / medium / strong bots as player models) play 40 levels through the REAL selector, skill model and live assist. Target average win rate is 70-80%.

| Player | Levels | Wins | Win rate | Win rate first 15 | Win rate last 25 | Avg L played | S final |
|---|---|---|---|---|---|---|---|
| weak | 40 | 15 | 38% | 47% | 32% | 632 | 688 |
| medium | 40 | 27 | 68% | 67% | 68% | 700 | 907 |
| strong | 40 | 40 | 100% | 100% | 100% | 1005 | 1330 |

## Notes

- Ratings are computed by the medium bot (S_ref 1000) and a least-squares fit from raw difficulty features for the rest of the pool.
- The QA player sim uses the same `Selector`, `SkillModel`, and `LiveAssist` classes the app uses - no separate logic.
- Generated at 2026-12-08T03:09:11.090021Z (sim wall time 9.2s).
