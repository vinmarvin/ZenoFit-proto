# Zenofit · Group Assignment 4 · Same Build, Two Headsets

**Extended Reality · Realitas X · EF234711 / EA234505 · Semester 2026/1**
**Team:** Lebah Ganteng · Group 4 · **Class:** IF
**Due:** Mon 30 Nov 2026, 23:59 WIB.

**Our promise.** On Meta Quest 2 (Qualcomm Snapdragon XR2 Gen 1) at 90 Hz, every frame of our scene must be ready in 11.11 ms.

**Low end.** On Meta Quest 2, Run B achieved an average of 88 FPS with a lowest FPS of 40. App GPU time was not shown, so the 90 FPS target was **not met**.

**High end.** On PICO 4 Ultra, Run A achieved 72 average FPS and 72 lowest FPS. App GPU time was not shown. The configured 72 FPS target was **met**, but the promised 90 FPS target was not tested.

**Why they differ.** PICO 4 Ultra maintained a more stable frame rate at 72 Hz than Quest 2. However, increasing the resolution scale to 2x on PICO 4 Ultra reduced its average FPS to 45, despite the higher CPU and GPU settings.

---

## 1 · Stated budget

| Item | Our answer |
| --- | --- |
| Target headset and chipset (the device we promise for) | Meta Quest 2 — Qualcomm Snapdragon XR2 Gen 1 |
| Refresh rate (Hz) | 90 |
| Frame time budget (ms) = 1000 ÷ Hz | 11.11 ms |
| Scene budget (triangles or splats, and draw calls if you know them) | 1,300,000 triangles |
| Share of the GA3 reconstruction and of the generated asset | Water bottle: 5,204 triangles (0.40%). Zeno: 19,500 triangles (1.50%). |
| Where this budget came from (README Section 11, GA3.md 3.1, other) | GA3.md Section 3.1 |

---

## 2 · Test scene, path and settings

### 2.1 What we tested

| Item | Our answer |
| --- | --- |
| Build type (Unity APK, WebXR URL, other) and version or commit | Godot Android APK. Commit version not recorded. |
| How it was opened on the headset | Installed APK |
| Measuring tool and version | OVR Metrics Tool on Quest 2 and Pico Metrics Tool on PICO 4 Ultra. Exact versions not recorded. |
| Date, place and who wore the headset | 29–30/11/2026. Game Developer and Software Tester. Location not recorded. |

### 2.2 The 60 second path (identical on every device)

| Hold | 20 seconds looking at | Why we chose it |
| --- | --- | --- |
| Start view | Main Menu | The main menu contains only a few 3D objects, including Zeno, UI panels, and the environment. |
| **Worst view** (most triangles or splats in sight) | Mini Game Board Smash | This mini-game repeatedly spawns interactive 3D objects, increasing the rendering and processing workload. |
| Asset up close | Hit Target | The target moves closer to the player and occupies a larger portion of the field of view. |

### 2.3 Settings per run

| Run | Device | Refresh rate (Hz) | Foveation level | Resolution scale | Quality level | Anything else we changed |
| --- | --- | --- | --- | --- | --- | --- |
| A | Quest 2 | 72 | Normal | Full | Default | None |
| A | PICO 4 Ultra | 72 | Normal | Full | Default | None |
| B | Quest 2 | 90 | Normal | Full | Default | None |
| B | PICO 4 Ultra | 72 | Normal | 2x | Default | CPU High, GPU High |

Run B on Quest 2 increased the refresh rate from 72 Hz to 90 Hz.

Run B on PICO 4 Ultra increased the resolution scale to 2x and changed the CPU and GPU settings to High. Therefore, the PICO test contains multiple changes and cannot isolate the effect of a single variable.

---

## 3 · Results per device

| Run | Device | Avg FPS | Lowest FPS | App GPU time (ms) | CPU utilisation (%) | Stale frames | Evidence file in ga4/ |
| --- | --- | --- | --- | --- | --- | --- | --- |
| A | Quest 2 | 72 | 30 | not shown | 30 | not shown | [Quest 2 A](ga4/worstquest2A.jpg) |
| A | PICO 4 Ultra | 72 | 72 | not shown | 35 | not shown | [Pico A](ga4/picoA.jpg) |
| B | Quest 2 | 88 | 40 | not shown | 40 | not shown | [Quest 2 B](ga4/worstquest2B.jpg) |
| B | PICO 4 Ultra | 45 | 40 | not shown | 24 | not shown | [Pico B](ga4/picoB.jpg) |

The CPU and GPU settings on PICO 4 Ultra were set to High during Run B. Whether the CPU and GPU levels were locked was not recorded.

App GPU time and stale frame counts for the full test were not available in the recorded results.

![Overlay at the worst view, low end](ga4/quest2A.jpg)

*Figure 1. Meta Quest 2 at the worst view, Run A. Date: 30/11/2026.*

![Overlay at the worst view, high end](ga4/picoA.jpg)

*Figure 2. PICO 4 Ultra at the worst view, Run A. Date: 30/11/2026.*

![Overlay at the worst view, low end, Run B](ga4/quest2B.jpg)

*Figure 3. Meta Quest 2 at the worst view, Run B. Date: 30/11/2026.*

![Overlay at the worst view, high end, Run B](ga4/picoB.jpg)

*Figure 4. PICO 4 Ultra at the worst view, Run B. Date: 30/11/2026.*

---

## 4 · Verdict per device

| Device | Budget (ms) | Measured at the worst view | Met or not met | Bottleneck: CPU or GPU, and the number that shows it |
| --- | --- | --- | --- | --- |
| Quest 2 — Run A | 13.89 | 72 average FPS, 30 lowest FPS | Not met consistently | Not determined. CPU utilisation was 30%, but CPU and GPU frame times were unavailable. |
| PICO 4 Ultra — Run A | 13.89 | 72 average FPS, 72 lowest FPS | Met for the configured 72 FPS target | No frame rate reduction was observed. CPU utilisation was 35%. |
| Quest 2 — Run B | 11.11 | 88 average FPS, 40 lowest FPS | Not met | Not determined. CPU utilisation was 40%, but CPU and GPU frame times were unavailable. |
| PICO 4 Ultra — Run B | 13.89 | 45 average FPS, 40 lowest FPS | Not met | Increased rendering workload is a possible cause. CPU utilisation was 24%, but GPU frame time was unavailable. |

Quest 2 did not consistently meet the promised 90 FPS target.

PICO 4 Ultra successfully maintained 72 FPS during Run A, but failed to maintain the configured refresh rate after increasing the resolution scale in Run B. Its performance at 90 Hz was not tested.

---

## 5 · Why the two headsets differ

Meta Quest 2 uses the Snapdragon XR2 Gen 1 chipset, while PICO 4 Ultra uses the newer Snapdragon XR2 Gen 2 chipset with greater graphics processing capability.

During Run A, both headsets achieved an average of 72 FPS, corresponding to an average frame interval of 13.89 ms. However, Quest 2 dropped to 30 FPS, while PICO 4 Ultra maintained a minimum of 72 FPS.

During Run B, PICO 4 Ultra's average FPS decreased to 45 after increasing the resolution scale to 2x and changing the CPU and GPU settings to High. The increased rendering resolution may have contributed to the additional GPU workload.

The exact CPU or GPU bottleneck cannot be confirmed because App GPU time and CPU frame time were not available during testing.

---

## 6 · One change we tested

### Meta Quest 2

| Item | Our answer |
| --- | --- |
| The one change | Increased the refresh rate from 72 Hz to 90 Hz. |
| Device it was tested on | Meta Quest 2 |
| Before (Run A) at the worst view | 72 average FPS, 30 lowest FPS, App GPU time not shown. |
| After (Run B) at the worst view | 88 average FPS, 40 lowest FPS, App GPU time not shown. |
| What we lost | No intentional reduction in visual quality. However, CPU utilisation increased from 30% to 40%, and the application could not consistently maintain 90 FPS. |
| Will we keep it for the Final Project? Why? | Not yet. Although increasing the refresh rate improved the average FPS, further optimisation is required to maintain a stable 90 FPS during demanding gameplay scenes. |

Increasing the refresh rate improved the average FPS by 22.22% and the lowest FPS by 33.33%.

### PICO 4 Ultra — Additional experiment

| Item | Our answer |
| --- | --- |
| Changes | Increased the resolution scale from Full to 2x and changed CPU and GPU settings to High. |
| Device it was tested on | PICO 4 Ultra |
| Before (Run A) at the worst view | 72 average FPS, 72 lowest FPS, App GPU time not shown. |
| After (Run B) at the worst view | 45 average FPS, 40 lowest FPS, App GPU time not shown. |
| What we lost | Frame rate and performance stability. The higher resolution was intended to improve visual quality, but the average FPS decreased from 72 to 45. |
| Will we keep it for the Final Project? Why? | No. We will maintain the original Full resolution setting because it provides more stable performance and a smoother VR experience. |

Increasing the resolution scale together with the CPU and GPU settings resulted in a 37.50% reduction in average FPS and a 44.44% reduction in lowest FPS.

Since multiple settings were changed simultaneously, this experiment cannot determine the individual effect of resolution scaling or CPU and GPU settings.

---

## 7 · Limitation (required)

**Our measurement** can be trusted for the observed FPS and CPU utilisation during the 60-second test, but not for detailed GPU performance or long-term gameplay stability, because App GPU time was not shown and the testing duration was limited.

The PICO 4 Ultra experiment also changed multiple settings simultaneously, making it difficult to determine which individual setting caused the performance reduction.

**On the low end headset, our build still cannot** maintain a stable 90 FPS during demanding gameplay scenes, particularly during boxing exercises. This may be caused by the number of interactive objects, collision detection processes, and animations being processed simultaneously.

---

## 8 · AI Use Statement (Level C)

| Item | Our answer |
| --- | --- |
| Level | C (working aid, disclosed) |
| Tools (name and version) | Antigravity, Claude, and ChatGPT. Exact versions not recorded. |
| What we used them for | Game development, code generation, debugging, performance analysis, and documentation assistance. |
| What we checked ourselves, and how | We manually tested the APK on Meta Quest 2 and PICO 4 Ultra, checked gameplay functionality, and recorded performance metrics using OVR Metrics Tool and Pico Metrics Tool. |
| Confirmation | All reported performance measurements were obtained directly from headset testing. Calculated percentages and frame budgets were derived from the recorded data. Unavailable metrics were marked as "not shown". |

---

## Sign-off

> Each member adds their own line, ticked, **in a commit made from their own GitHub account**.

- [x] Muhammad Rafi Budiman (5025231297) · My part was System Architect · I have read this GA4.md and agree it is true · date 30/11/2026
- [X] Rynofaldi Damario Dzaki (5025231042) · My part was Game Developer and Exercise Planner · I have read this GA4.md and agree it is true · date 30/11/2026
- [X] Muhammad Naufal Dzakwan (5025231234) · My part was UI/UX Design and Sounds Maker · I have read this GA4.md and agree it is true · date 30/11/2026
- [X] Ryan Marvin Sirait (5025231215) · My part was Game Developer and Software Testing · I have read this GA4.md and agree it is true · date 29/11/2026.