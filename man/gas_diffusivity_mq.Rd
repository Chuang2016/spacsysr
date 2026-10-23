\name{gas_diffusivity_mq}
\alias{gas_diffusivity_mq}
\title{Soil gas diffusivity (Millington-Quirk)}
\description{
Relative gas diffusivity \eqn{D_p/D_0} of a soil from its air-filled
porosity and total porosity: \eqn{D_p/D_0 = \epsilon^{10/3} / \Phi^2},
the widely used Millington & Quirk (1961) model (best-performing of
the classical models for intact soils; Jin & Jury 1996).
}
\usage{gas_diffusivity_mq(eps_air, porosity)}
\arguments{
\item{eps_air}{air-filled porosity (m3 air m-3 soil), scalar or vector.}
\item{porosity}{total porosity (m3 pore m-3 soil), same length or scalar.}
}
\value{Relative diffusivity \eqn{D_p/D_0} in [0, 1].}
\references{
Millington, R.J. & Quirk, J.P. (1961). Permeability of porous solids.
Transactions of the Faraday Society 57, 1200-1207.

Jin, Y. & Jury, W.A. (1996). Characterizing the dependence of gas
diffusion coefficient on soil properties. Soil Science Society of
America Journal 60, 66-71.
}
\examples{
gas_diffusivity_mq(0.25, 0.50)   # moist loam
gas_diffusivity_mq(0.05, 0.50)   # near-saturated: ~100x lower
}
