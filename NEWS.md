# spacsysr 0.8.3

- Rice crop defaults recalibrated against Ziyang yield
  (obs 8.58/8.52/7.63 t/ha 2016-2018): rue 3.2, sla 0.03,
  add_req 100/900/700, larger transplant w0, lower n_conc.
  Simulated yield 6.94/7.37/6.03 t/ha (-13 to -21%).
  Key finding: single basal dose with 50% NO3 lost ~7 of
  13 g N m-2 to denitrification; split urea (NH4:NO3 = 0.7:0.3,
  basal/tillering/panicle) was required for realistic growth.
- CH4 defaults: f_het_meth 0.25, ch4_f_ch4_co2 0.35,
  ch4_eta_inhib 0.05, up_frac_max 1.0. Ziyang: CH4 R2 = 0.35
  (mean 0.205 vs obs 0.201), N2O R2 = 0.37.

# spacsysr 0.8.2

- Ponding gains `target_schedule` (data.frame date/target_mm step
  function in `ponding` list): seasonal water-depth management
  (shallow -> deep flood -> midseason drainage -> refill -> dry-down)
  instead of a constant target. `pond_water_step()` now drains
  excess above target. Constant-depth ponding erased interannual
  CH4 differences; with the Ziyang database irrigation schedule
  CH4 r rose 0.30 -> 0.56.
- CH4 defaults recalibrated (Ziyang SR 2016-2018, n = 82):
  `f_het_meth` 0.7, `ch4_f_ch4_co2` 0.45, `ch4_eta_inhib` 0.1,
  `ch4_vr_max` 0.001, `ch4_vs_max` 1e-6. CH4 mean 0.187 vs obs
  0.201 g m-2 d-1, R2 = 0.31; N2O R2 = 0.40 (both > 0.3).
  Deepening 2016 flood 65 -> 80/100 mm had no effect (soil already
  saturated).

# spacsysr 0.8.1

- `spacsys_lite_run()` gains `sowing_dates`: annual crop reset
  (phenology/biomass/LAI/root depth) on each sowing/transplanting
  date while soil C/N/water pools carry over; a fraction
  `params$residue_return_frac` (default 0.3) of standing biomass C
  returns to top-layer litter. Fixes multi-year runs maturing once
  and never regrowing (LAI ~ 0 in later years).
- Methane kinetics exposed via `params` in the lite driver:
  `ch4_vr_max`, `ch4_vs_max`, `ch4_kr`, `ch4_ks`, `ch4_ko2`,
  `ch4_eta_inhib`, `ch4_f_ch4_co2`, `ch4_k_diff`, `ch4_o2_rol_rate`
  (previously `ch4_lite_step()` defaults were used silently and
  `f_ch4_co2` was hard-coded 0.3; now an argument).
- CH4 substrate defaults calibrated on Ziyang paddy SR treatment
  (2016-2018, n = 82): `f_het_meth` 0.05 -> 1.0,
  `ch4_f_ch4_co2` 0.3 -> 0.45, `ch4_eta_inhib` 0.1 (unchanged;
  smaller values degraded r). Simulated CH4 mean 0.208 vs observed
  0.201 g m-2 d-1, r = 0.30 (was mean 0.022, r = 0.17). With
  database parameters and sowing reset, N2O r = 0.79 (R2 = 0.62).

# spacsysr 0.8.0

- New soil oxygen module (`R/soil_o2.R`): `gas_diffusivity_mq()`
  (Millington-Quirk relative diffusivity), `soil_o2_profile()`
  (steady-state diffusion-consumption O2 profile from layer moisture
  and heterotrophic respiration) and `o2_response_factors()` (O2
  control of denitrification, nitrification and the N2O/(N2O+N2)
  product ratio). `spacsys_lite_run()` gains an opt-in
  `params$use_o2_module`: daily O2 profiles replace the WFPS proxies
  in `soilcn_lite_step()` (new `o2_pct` argument) and two extra
  outputs `o2_top` / `o2_root` are returned when it is on (output
  is otherwise identical to < 0.8.0; default behaviour unchanged). Designed for calibration/validation
  against measured soil O2, temperature and moisture in upland N2O
  studies; see the new `soil-o2-n2o` vignette with a synthetic
  90-day upland example dataset (`inst/extdata/upland_weather.csv`,
  `upland_o2_obs.csv`; generators in `data-raw/`).

# spacsysr 0.6.1

- Real NWP forecasts, no API key: new `openmeteo_forecast()` (deterministic
  10-16 d forecast, drop-in replacement for `synthetic_nwp()` output) and
  `openmeteo_ensemble()` (one model's ensemble, e.g. ICON seamless EPS
  40 members) in `R/openmeteo.R` -- pure base R, hand-parsed JSON so the
  package keeps zero dependencies. `forecast_yield_ensemble()` now also
  accepts a per-member `nwp` list (one NWP segment per tail) for fully
  NWP-driven ensembles.

# spacsysr 0.6.0

- New forecast-chain module (`R/forecast.R`): rolling ensemble yield
  forecasting that couples the lite crop model with short-term weather
  forecasts. Three-segment weather chain -- observed weather up to the
  issue date | NWP forecast (7-10 d) | analogue-year scenario ensemble
  for the rest of the season -- via `stitch_weather()` /
  `tail_scenarios()`; `forecast_yield_ensemble()` runs the lite model
  per member and returns above-ground biomass P10/P50/P90 bands plus
  the final grain-yield distribution. `synthetic_nwp()` degrades true
  future weather with lead-time-dependent error (AR(1) temperature
  error, wet/dry flips + log-normal amount noise for precipitation)
  as a hindcast-lab stand-in for real NWP products (CMA / ECMWF /
  Open-Meteo); swap its output for the real forecast in operations.
- New `hindcast_experiment()` + `hindcast_skill()`: leave-one-year-out
  rolling hindcast protocol answering "does the final-yield forecast
  get more accurate through the season?" -- perfect-model setup
  (validates the forecast-chain design, not the crop model itself),
  with RMSE/bias/MAE/spread and a climatology skill score per issue
  date. New vignette `forecast-yield` works a full example
  (rice + wheat) on synthetic Hefei-like weather.
- New season helpers `season_slice()` / `available_pyears()`
  (cross-year seasons such as winter wheat supported).

# spacsysr 0.5.0

- New optional ponding module (`R/ponding.R`): `pond_water_step()`
  (ponded depth balance coupled to topsoil, plow-pan percolation,
  auto-irrigation to `target_mm`) and `pond_gas_step()` (dissolved
  CH4/N2O in floodwater: water-column CH4 oxidation + diffusive
  water-air exchange; plant/ebullition CH4 bypasses). Enabled via
  `ponding` in `spacsys_lite_run()` (new `pond_mm` output).
- New `run_scenarios()`: batch-run management scenarios
  (fertiliser x irrigation x ponding) into one carbon-footprint
  comparison table.
- Calibration fixes for flooded conditions: N2O fraction of
  denitrification declines toward saturation (complete denitrification
  to N2); new `f_het_meth` param scales methanogenic substrate;
  rhizospheric O2 from radial oxygen loss (`o2_rol_rate`) keeps
  methanotrophy alive in flooded soil.

# spacsysr 0.4.1

- Weather: new `rad_angstrom_prescott()` (FAO56 Angstrom-Prescott) --
  `weather_complete()` now accepts an optional `sunshine` (h d-1) column.
  Radiation priority: measured `rad` > sunshine-derived > Hargreaves
  temperature-difference; PET `auto` uses Priestley-Taylor whenever
  radiation is measured or sunshine-derived.

# spacsysr 0.4.0

- New: methane module per manual eq. 210-215 -- `ch4_plant_transport()`
  (aerenchyma transport, eq. 214), `ch4_ebullition()` (simplified eq. 215)
  and `ch4_lite_step()` (daily layer CH4 balance: production from anoxic
  respiration, rhizospheric + soil methanotrophic oxidation, plant
  transport, ebullition, atmospheric diffusion). Kinetic parameters without
  manual defaults are illustrative literature-typical values.
- New: CO2 autotrophic respiration -- `root_respiration()`,
  `shoot_respiration()`, `co2_autotrophic()` (maintenance + growth
  respiration; anoxic fraction diverted to CH4).
- New: GHG aggregation -- `ghg_co2eq()` (IPCC AR6 GWP100 defaults) and
  `ghg_footprint()` (seasonal CO2/CH4/N2O budget + yield-scaled carbon
  footprint intensity from a `spacsys_lite_run()` output).
- `spacsys_lite_run()` now simulates soil CH4 and autotrophic CO2:
  new output columns `ch4` (g CH4 m-2 d-1), `co2_auto_c`,
  `co2_total_c` (g C m-2 d-1); `soil_init()` gains `ch4_init`.
- New vignette `tutorial`: full package usage tutorial.

# spacsysr 0.3.0

- New: simplified ("lite") daily integrated model `spacsys_lite_run()`
  coupling soil water, C/N cycling and crop growth with water/nitrogen
  stress responses -- few parameters, minimal inputs.
- New `R/weather.R`: Hargreaves / Priestley-Taylor PET, solar radiation
  estimation, thermal time, daylength, `weather_complete()`.
- New `R/plant_lite.R`: thermal-time phenology (Dindex 0-3), RUE-based
  growth co-limited by temperature/water/nitrogen, stage-dependent
  partitioning, senescence litter return, root elongation
  (wheat/rice/maize/generic parameter sets).
- New `R/soilcn_lite.R`: two-pool (litter+humus) decomposition with C:N
  stoichiometric mineralisation/immobilisation + simplified
  nitrification/denitrification.
- New `R/driver_lite.R`: `soil_init()` minimal-input soil builder,
  `root_weights()`, integrated daily driver.
- New parameter `up_frac_max` in `spacsys_default_params()` (max daily
  fraction of root-zone mineral N available for uptake).
- New vignette `lite-wheat` demonstrating water x nitrogen response.

# spacsysr 0.2.0

- New: Farquhar C3 / Yin & Struik C4 leaf photosynthesis + canopy
  sun/shade integration (manual ch. 2.2).
- New: 1-D Richards equation solver (Brooks-Corey / van Genuchten,
  Picard + Thomas), soil heat conduction, annual-wave lower BC
  (manual ch. 6-7).
- Note: manual eq. 301 (VG-Mualem) as printed differs from the standard
  Mualem form and is flagged "check against code"; the standard form is
  implemented.

# spacsysr 0.1.0

- First release: core SPACSYS soil biogeochemistry modules in pure base R.
- Response functions (Q10, moisture, WFPS, pH, Michaelis-Menten, inhibitor).
- SOM decomposition; simplified + microbiological nitrification/denitrification.
- N2O/NO emissions, NH3 volatilisation, CH4 production/oxidation.
- Plant respiration, tipping-bucket water balance, daily driver `spacsys_run()`.
- Bundled paddy example data and N2O vignette.
