!> Precision-based floor on the solver tolerances of a test case.
!!
!! The unit test cases were written for double precision, and several of
!! their absolute solver tolerances lie below what a single precision build
!! can reach. Called right after the case file is read, this module raises
!! each such tolerance to \f$\max(\mathrm{case\ value}, x\,\epsilon)\f$, where
!! \f$\epsilon\f$ is `NEKO_EPS` of the build. A key that the case does not set
!! is never added, and every raised key is written to the log.
!!
!! In double or higher working precision the routine returns at once and
!! changes nothing. Several cases set absolute tolerances of 1e-16, below
!! \f$\epsilon\f$ of double precision, which a floor would raise.
!!
!! Below double precision the floor applies to cases with
!! `case.fluid.strict_convergence` set to true or with a `steady` simulation
!! component, and to no other case. In single precision a strict case stops
!! with an error when a Krylov solver cannot reach its tolerance, and a
!! steady component never detects the steady state if the solver noise lies
!! above its `tol`. Unsteady cases that set `strict_convergence` are floored
!! as well, although a pressure floor moves the sensitivities of unsteady
!! cases away from the double precision ones: a relative difference of 2e-3
!! at \f$x = 10\f$, against 1e-6 at the case values, measured when this
!! floor was written.
!!
!! The factors \f$x\f$ were measured on the CPU backend, single rank, with
!! the unit cases of the sensitivity and steady-objective drivers. The PDE
!! filter and optimiser tolerances are not touched: single precision reaches
!! their case values, and loosening the filter tolerance degraded the
!! results.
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
  use num_types, only: rp, dp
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
  !> PILOT ONLY: epsilon the floor uses.
  real(kind=dp), save :: pilot_eps = 0.0_dp

contains

  !> Raise the solver tolerances of a steady-type case to the floor, below
  !! double precision only.
  !! @param params The case file, as read by `json_read_file`.
  subroutine solver_tolerance_floor_apply(params)
    type(json_file), intent(inout) :: params
    logical :: strict, has_steady, found
    integer :: n, i
    character(len=:), allocatable :: comp_type
    character(len=64) :: comp_path

    character(len=32) :: env
    integer :: st

    ! PILOT ONLY: NEKO_TOP_PILOT_FLOOR_EPS=<eps> applies the floor with that
    ! epsilon in any precision; NEKO_TOP_PILOT_FLOOR_EPS=0 disables it.
    call get_environment_variable('NEKO_TOP_PILOT_FLOOR_EPS', env, status = st)
    if (st .eq. 0 .and. len_trim(env) .gt. 0) then
       read(env, *) pilot_eps
       if (pilot_eps .le. 0.0_dp) return
       call neko_log%message('PILOT floor epsilon override: ' // trim(env))
    else
       pilot_eps = real(NEKO_EPS, kind=dp)
       ! Double or higher precision reaches every case value.
       if (epsilon(1.0_rp) .le. epsilon(1.0_dp)) return
    end if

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
    character(len=64) :: keys
    integer :: kst

    ! PILOT ONLY: NEKO_TOP_PILOT_FLOOR_KEYS restricts the floor to paths
    ! containing one of its comma-separated tags.
    call get_environment_variable('NEKO_TOP_PILOT_FLOOR_KEYS', keys, &
         status = kst)
    if (kst .eq. 0 .and. len_trim(keys) .gt. 0) then
       if (.not. pilot_key_selected(trim(keys), path)) return
    end if

    call params%get(path, case_value, found)
    if (.not. found) return

    floor_value = factor * pilot_eps
    if (case_value .ge. floor_value) return

    call params%update(path, floor_value, found)
    call neko_log%message('Solver tolerance floor: ' // path)
    write(log_buf, '(A,ES12.5,A,ES12.5)') '  raised from ', case_value, &
         ' to ', floor_value
    call neko_log%message(log_buf)

  end subroutine raise_to_floor

  !> PILOT ONLY: is one comma-separated tag of keys a substring of path.
  logical function pilot_key_selected(keys, path) result(sel)
    character(len=*), intent(in) :: keys, path
    integer :: i0, i1
    sel = .false.
    i0 = 1
    do while (i0 .le. len(keys))
       i1 = index(keys(i0:), ',')
       if (i1 .eq. 0) then
          i1 = len(keys) + 1
       else
          i1 = i0 + i1 - 1
       end if
       if (i1 .gt. i0) then
          if (index(path, keys(i0:i1-1)) .gt. 0) sel = .true.
       end if
       i0 = i1 + 1
    end do
  end function pilot_key_selected

end module solver_tolerance_floor
