!> Precision-based floor on the solver tolerances of a test case.
!!
!! The unit test cases were written for double precision, and several of
!! their absolute solver tolerances lie below what a single precision build
!! can reach. Called right after the case file is read, this module raises
!! each such tolerance to \f$\max(\mathrm{case\ value}, x\,\epsilon)\f$, where
!! \f$\epsilon\f$ is `NEKO_EPS` of the build. A key that the case does not set
!! is never added, and every raised key is written to the log.
!!
!! The floor applies to steady-type cases only: those with
!! `case.fluid.strict_convergence` set to true or with a `steady` simulation
!! component. In single precision a strict case stops with an error when a
!! Krylov solver cannot reach its tolerance, and a steady component never
!! detects the steady state if the solver noise lies above its `tol`. The
!! unsteady cases are left as they are: single precision runs them at the
!! case values without error, and a floor on their pressure tolerance moves
!! their sensitivities away from the double precision ones (relative
!! difference 2e-3 at \f$x = 10\f$, against 1e-6 at the case values).
!!
!! The factors \f$x\f$ were measured on the CPU backend, single rank, with
!! the unit cases of the sensitivity and steady-objective drivers. In double
!! precision every floored value in those cases lies at least 4.5e3 times
!! above its floor, so the floor changes nothing there. The PDE filter and
!! optimiser tolerances are not touched: single precision reaches their case
!! values, and loosening the filter tolerance degraded the results.
!!
!! Covered keys: the velocity, pressure and scalar Krylov
!! `absolute_tolerance` of `case.fluid` and `case.scalar`, the velocity and
!! scalar ones of `case.adjoint_fluid` and `case.adjoint_scalar`, and the
!! `tol` of every `steady` simulation component. The adjoint pressure solver
!! reads `case.fluid.pressure_solver.absolute_tolerance`, so the fluid
!! pressure floor covers the adjoint as well. Not covered: the array forms
!! `case.scalars[i]` and `case.adjoint_scalars[i]`, which no unit case uses,
!! and a `steady` component without an explicit `tol`, which keeps its
!! default of 1e-6 since no key is ever added.
module solver_tolerance_floor
  use json_module, only: json_file
  use num_types, only: dp
  use math, only: NEKO_EPS
  use logger, only: neko_log
  implicit none
  private

  !> Floor factor for the velocity Krylov `absolute_tolerance`. Measured
  !! window: 1 (steady cases converge within 117 iterations) to 10.
  real(kind=dp), parameter :: velocity_factor = 1.0_dp
  !> Floor factor for the scalar Krylov `absolute_tolerance`. Measured lowest
  !! factor that converges: 1 (2 to 3 iterations).
  real(kind=dp), parameter :: scalar_factor = 1.0_dp
  !> Floor factor for the pressure Krylov `absolute_tolerance`. Measured
  !! window: 10 to 30. At 3 the pressure solve stalls at 1.17e-6 after 800
  !! iterations, a residual floor of 10 to 16 epsilon.
  real(kind=dp), parameter :: pressure_factor = 30.0_dp
  !> Floor factor for the `tol` of a `steady` simulation component. Measured
  !! window at a time step of 0.01: 1e3 to 3e4. Below it the steady state is
  !! never detected; above it the scalar of the steady-log cases converges.
  real(kind=dp), parameter :: steady_factor = 1.0e4_dp

  public :: solver_tolerance_floor_apply

contains

  !> Raise the solver tolerances of a steady-type case to the floor.
  !! @param params The case file, as read by `json_read_file`.
  subroutine solver_tolerance_floor_apply(params)
    type(json_file), intent(inout) :: params
    logical :: strict, has_steady, found
    integer :: n, i
    character(len=:), allocatable :: comp_type
    character(len=64) :: comp_path

    strict = .false.
    call params%get('case.fluid.strict_convergence', strict, found)

    has_steady = .false.
    call params%info('case.simulation_components', found, n_children = n)
    if (found) then
       do i = 1, n
          write(comp_path, '(A,I0,A)') 'case.simulation_components[', i, ']'
          call params%get(trim(comp_path) // '.type', comp_type, found)
          if (found) has_steady = has_steady .or. comp_type .eq. 'steady'
       end do
    end if

    if (.not. (strict .or. has_steady)) return

    call raise_to_floor(params, &
         'case.fluid.velocity_solver.absolute_tolerance', velocity_factor)
    call raise_to_floor(params, &
         'case.adjoint_fluid.velocity_solver.absolute_tolerance', &
         velocity_factor)
    call raise_to_floor(params, &
         'case.fluid.pressure_solver.absolute_tolerance', pressure_factor)
    call raise_to_floor(params, &
         'case.scalar.solver.absolute_tolerance', scalar_factor)
    call raise_to_floor(params, &
         'case.adjoint_scalar.solver.absolute_tolerance', scalar_factor)

    if (.not. has_steady) return
    do i = 1, n
       write(comp_path, '(A,I0,A)') 'case.simulation_components[', i, ']'
       call params%get(trim(comp_path) // '.type', comp_type, found)
       if (.not. found) cycle
       if (comp_type .ne. 'steady') cycle
       call raise_to_floor(params, trim(comp_path) // '.tol', steady_factor)
    end do

  end subroutine solver_tolerance_floor_apply

  !> Raise one tolerance to `factor * NEKO_EPS` if the case sets it lower.
  !! @param params The case file.
  !! @param path JSON path of the tolerance.
  !! @param factor Floor in units of `NEKO_EPS`.
  subroutine raise_to_floor(params, path, factor)
    type(json_file), intent(inout) :: params
    character(len=*), intent(in) :: path
    real(kind=dp), intent(in) :: factor
    real(kind=dp) :: case_value, floor_value
    logical :: found
    character(len=80) :: log_buf

    call params%get(path, case_value, found)
    if (.not. found) return

    floor_value = factor * real(NEKO_EPS, kind=dp)
    if (case_value .ge. floor_value) return

    call params%update(path, floor_value, found)
    call neko_log%message('Solver tolerance floor: ' // path)
    write(log_buf, '(A,ES12.5,A,ES12.5)') '  raised from ', case_value, &
         ' to ', floor_value
    call neko_log%message(log_buf)

  end subroutine raise_to_floor

end module solver_tolerance_floor
