module Clubs
  class CoursesController < BaseController
    before_action :require_admin
    before_action :set_course, only: [ :edit, :update, :destroy ]

    def index
      @courses_by_region = current_club.courses.order(:region, :name)
        .group_by { |course| course.region.presence || "Unassigned" }
    end

    def new
      @course = current_club.courses.new
    end

    def create
      @course = current_club.courses.new(course_params)
      if @course.save
        redirect_to club_courses_path(current_club), notice: "Course added."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @course.update(course_params)
        redirect_to club_courses_path(current_club), notice: "Course updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @course.destroy
      redirect_to club_courses_path(current_club), notice: "Course removed."
    end

    private

    def set_course
      @course = current_club.courses.find(params[:id])
    end

    def course_params
      params.require(:course).permit(:name, :address, :region)
    end
  end
end
