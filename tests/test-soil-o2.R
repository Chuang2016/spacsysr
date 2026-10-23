## Tests for the soil oxygen module (base R, stopifnot style).
library(spacsysr)

ok <- function(msg) cat("ok -", msg, "\n")

## --- gas_diffusivity_mq -------------------------------------------------
stopifnot(gas_diffusivity_mq(0, 0.5) == 0)
stopifnot(abs(gas_diffusivity_mq(0.5, 0.5) - 0.5^(10 / 3) / 0.25) < 1e-9)
d <- gas_diffusivity_mq(c(0.05, 0.15, 0.25), 0.5)
stopifnot(all(diff(d) > 0), all(d >= 0 & d <= 1))
ok("gas_diffusivity_mq")

## --- soil_o2_profile ----------------------------------------------------
dry <- soil_o2_profile(c(0.20, 0.22, 0.24), c(0.45, 0.45, 0.45),
                       c(200, 300, 500), c(3, 1.5, 0.5))
wet <- soil_o2_profile(c(0.40, 0.42, 0.44), c(0.45, 0.45, 0.45),
                       c(200, 300, 500), c(3, 1.5, 0.5))
stopifnot(all(dry > wet), all(dry <= 20.9), all(wet >= 0))
stopifnot(dry[1] > dry[3])                    # declines with depth
sat <- soil_o2_profile(c(0.45, 0.45, 0.45), c(0.45, 0.45, 0.45),
                       c(200, 300, 500), c(3, 1.5, 0.5))
stopifnot(sat[3] == 0)                        # saturated -> anoxic
no_resp <- soil_o2_profile(c(0.3, 0.3, 0.3), c(0.45, 0.45, 0.45),
                           c(200, 300, 500), c(0, 0, 0))
stopifnot(all(abs(no_resp - 20.9) < 1e-6))     # no sink -> atmospheric
ok("soil_o2_profile")

## --- o2_response_factors ------------------------------------------------
of <- o2_response_factors(c(20.9, 10, 2, 0.2, 0))
stopifnot(of$f_denit[1] < 0.02, of$f_denit[5] == 1)
stopifnot(all(diff(of$f_denit) > 0))          # rises as O2 falls
stopifnot(abs(of$f_nit_o2[1] - 1) < 1e-9)     # normalised in free air
stopifnot(all(diff(of$n2o_ratio) < 0))        # ratio falls as O2 falls
p <- spacsys_default_params()
stopifnot(of$n2o_ratio[5] >= p$n2o_ratio_min,
          of$n2o_ratio[1] <= p$n2o_ratio_max)
ok("o2_response_factors")

## --- soilcn_lite_step with O2 -------------------------------------------
pools <- list(c_litter = 500, c_humus = 5000, nh4 = 5, no3 = 1)
s_ref <- soilcn_lite_step(pools, 25, 30, 45, 6.5, 0.2)
s_ox  <- soilcn_lite_step(pools, 25, 30, 45, 6.5, 0.2, o2_pct = 18)
s_anox <- soilcn_lite_step(pools, 25, 30, 45, 6.5, 0.2, o2_pct = 0)
stopifnot(s_anox$n_denitrified > s_ox$n_denitrified)
stopifnot(s_anox$n_nitrified < s_ox$n_nitrified)
ok("soilcn_lite_step O2 integration")

## --- driver switch -------------------------------------------------------
set.seed(3); n <- 60
w <- data.frame(date = seq(as.Date("2026-05-01"), by = "day",
                           length.out = n),
                tmax = 28 + rnorm(n, 0, 1.5), tmin = 18 + rnorm(n, 0, 1.2),
                precip = pmax(0, rnorm(n, 2, 5)))
soil <- soil_init(depth_mm = c(200, 300, 500), soc = c(1500, 800, 400),
                  nh4_init = 0.5, no3_init = 1.0)
mz <- crop_default_params("maize")
off <- spacsys_lite_run(w, soil, crop = mz, lat_deg = 32)
p2 <- spacsys_default_params(); p2$use_o2_module <- TRUE
on <- spacsys_lite_run(w, soil, crop = mz, params = p2, lat_deg = 32)
stopifnot(is.null(off$o2_top), !any(is.na(on$o2_top)))
stopifnot(all(on$o2_top >= 0 & on$o2_top <= 20.9))
stopifnot(!isTRUE(all.equal(sum(off$n2o), sum(on$n2o))))
## default behaviour unchanged when module off (regression guard)
stopifnot(isTRUE(all.equal(off, spacsys_lite_run(w, soil, crop = mz,
                                                 lat_deg = 32))))
ok("spacsys_lite_run use_o2_module")
