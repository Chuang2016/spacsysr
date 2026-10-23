## Synthetic upland O2 / N2O example dataset --------------------------------
## Generates inst/extdata/upland_weather.csv and upland_o2_obs.csv:
## a 90-day upland maize season with measured-style soil temperature,
## moisture and O2 at 10/20/30 cm plus chamber N2O fluxes on
## measurement days. "Observations" are simulated from known truth
## (O2 module with true parameters + an independent respiration
## model) plus realistic noise, so the calibration workflow in
## vignette soil-o2-n2o can be checked against the truth.
## Synthetic data for method demonstration -- not field measurements.

library(spacsysr)
set.seed(2026)
n <- 90
dates <- seq(as.Date("2026-05-20"), by = "day", length.out = n)

## weather: warm season, distinct rain events (days 12, 33-35, 58, 74)
precip <- pmax(0, rnorm(n, 0.8, 1.5))
precip[c(12, 58, 74)] <- c(38, 27, 45)
precip[33:35] <- c(18, 26, 12)
tmax <- 29 + 3.5 * sin(2 * pi * (1:n) / n) + rnorm(n, 0, 1.6)
tmin <- tmax - 9 + rnorm(n, 0, 1)
weather <- data.frame(date = dates, tmax = tmax, tmin = tmin,
                      precip = precip)
tsoil <- (tmax + tmin) / 2 - 1 + 2 * sin(2 * pi * (1:n) / n)  # 10 cm

## soil moisture by depth: bucket response to rain + ET drydown.
## 40 mm rain raises theta_10 by ~0.12; drydown ~0.01/d at surface.
theta_sim <- function(lag, amp, dry) {
  th <- numeric(n); th[1] <- 0.22
  for (d in 2:n) {
    rain_eff <- if (d - lag >= 1) precip[d - lag] else 0
    th[d] <- th[d - 1] + rain_eff * amp - dry * (0.8 + 0.4 * sin(d / 9))
    th[d] <- min(max(th[d], 0.12), 0.40)
  }
  th
}
th10 <- theta_sim(0, 0.0030, 0.010)
th20 <- theta_sim(1, 0.0022, 0.007)
th30 <- theta_sim(2, 0.0016, 0.005)
theta_obs <- cbind(pmin(0.44, th10 + rnorm(n, 0, 0.008)),
                   pmin(0.44, th20 + rnorm(n, 0, 0.008)),
                   pmin(0.44, th30 + rnorm(n, 0, 0.008)))

## "true" respiration by layer: SOC-weighted, Q10 temperature response
soc_w <- c(0.55, 0.30, 0.15)
resp_true <- sapply(1:n, function(d)
  5.5 * 2^((tsoil[d] - 20) / 10) * soc_w * (1 + 0.3 * sin(d / 5)))

## "observed" O2: true profile + sensor noise (+-0.4 %)
sat <- c(0.45, 0.45, 0.44)
depth_mm <- c(200, 300, 500)
o2_true <- t(sapply(1:n, function(d)
  soil_o2_profile(theta_obs[d, ], sat, depth_mm, resp_true[, d],
                  t_soil = tsoil[d])))
o2_obs <- o2_true + matrix(rnorm(n * 3, 0, 0.4), n, 3)
o2_obs[o2_obs > 20.9] <- 20.9
o2_obs[o2_obs < 0] <- 0

## "observed" N2O: full lite run with O2 module and TRUE parameters
soil <- soil_init(depth_mm = depth_mm, fc = c(0.30, 0.29, 0.28),
                  wp = c(0.12, 0.11, 0.105), sat = sat,
                  soc = c(1500, 800, 400), nh4_init = 0.5, no3_init = 1.0)
fert <- data.frame(date = as.Date(c("2026-05-28", "2026-07-01")),
                   nh4_add = c(9, 7), no3_add = c(0, 0))
p_true <- spacsys_default_params()
p_true$use_o2_module <- TRUE
p_true$o2_k_denit <- 1.2; p_true$n2o_ratio_max <- 0.5; p_true$o2_k_ratio <- 2.0
w_full <- weather_complete(weather, lat_deg = 32, t_base = 8)
truth <- spacsys_lite_run(w_full, soil, crop = crop_default_params("maize"),
                          params = p_true, n_inputs = fert, lat_deg = 32)

## chamber schedule: every 3 days + daily for 5 d after fertilisation
meas <- rep(FALSE, n)
meas[seq(1, n, by = 3)] <- TRUE
for (fd in as.Date(c("2026-05-28", "2026-07-01")))
  meas[dates >= fd & dates <= fd + 4] <- TRUE
n2o_obs <- ifelse(meas, truth$n2o * 1000 * exp(rnorm(n, 0, 0.35)), NA)

obs <- data.frame(date = dates, tsoil_10 = round(tsoil, 1),
                  theta_10 = round(theta_obs[, 1], 3),
                  theta_20 = round(theta_obs[, 2], 3),
                  theta_30 = round(theta_obs[, 3], 3),
                  o2_10 = round(o2_obs[, 1], 1),
                  o2_20 = round(o2_obs[, 2], 1),
                  o2_30 = round(o2_obs[, 3], 1),
                  n2o_mgN_m2_d = round(n2o_obs, 1))
write.csv(weather, "inst/extdata/upland_weather.csv", row.names = FALSE)
write.csv(obs, "inst/extdata/upland_o2_obs.csv", row.names = FALSE)
cat("wrote", nrow(obs), "days;",
    sum(!is.na(obs$n2o_mgN_m2_d)), "N2O measurement days;",
    "seasonal N2O truth:", round(sum(truth$n2o) * 10, 2), "kg/ha\n")
