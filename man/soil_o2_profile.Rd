\name{soil_o2_profile}
\alias{soil_o2_profile}
\title{Steady-state soil oxygen profile}
\description{
Solves the 1-D steady-state diffusion-consumption balance for soil
O2: atmospheric O2 (20.9\%) diffuses downward through each layer
(Millington-Quirk diffusivity from the layer's air-filled porosity)
while heterotrophic respiration consumes it. At steady state the
downward O2 flux across any depth equals the total consumption below
it (no-flux bottom boundary), so the concentration at each layer
midpoint follows by integrating the flux/diffusivity ratio from the
surface. Respiration is taken from the previous day in the coupled
driver (see \code{\link{spacsys_lite_run}}); for standalone use pass
any per-layer respiration estimate.
}
\usage{
soil_o2_profile(theta, sat, depth_mm, resp_c, t_soil = 20,
                o2_atm = 20.9, rq = 1.0)
}
\arguments{
\item{theta}{volumetric water content per layer (m3 m-3).}
\item{sat}{saturated water content (= porosity) per layer.}
\item{depth_mm}{layer thickness per layer (mm).}
\item{resp_c}{heterotrophic respiration per layer (g C m-2 d-1);
converted to O2 demand with the respiratory quotient (\code{rq} mol
O2 per mol CO2; g O2 = g C x 32/12 x rq).}
\item{t_soil}{soil temperature (deg C), scalar; corrects the free-air
diffusivity (\eqn{D_0 \propto T^{1.75}}).}
\item{o2_atm}{atmospheric O2 concentration (\%).}
\item{rq}{respiratory quotient (default 1).}
}
\value{O2 concentration (\% by volume) at each layer midpoint, floored at 0.}
\references{
Millington, R.J. & Quirk, J.P. (1961). Permeability of porous solids.
Transactions of the Faraday Society 57, 1200-1207.
}
\examples{
## dry vs wet loam, same respiration: wet profile turns anoxic
soil_o2_profile(theta = c(0.20, 0.22, 0.24), sat = c(0.45, 0.45, 0.45),
                depth_mm = c(200, 300, 500), resp_c = c(3, 1.5, 0.5))
soil_o2_profile(theta = c(0.40, 0.42, 0.44), sat = c(0.45, 0.45, 0.45),
                depth_mm = c(200, 300, 500), resp_c = c(3, 1.5, 0.5))
}
