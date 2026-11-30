# frozen_string_literal: true

class ArticlesController < ApplicationController
  before_action :check_user, only: %i[edit update create destroy myspace]
  before_action :set_owned_article, only: %i[edit update destroy]
  # uforesearchteam is left out on purpose: it holds the login/sign-up forms
  # (CSRF token, flash errors), so a cached copy breaks both.
  after_action :set_public_cache, only: %i[index show]

  include ArticlesHelper

  # GET /articles
  # GET /articles.json
  def index
    @menu = 'articles'
    @num_articles = num_articles
    @page_number = 1
    begin
      @page_number = params[:page].to_i if params[:page].present?
      last_page = (@num_articles / Ufo::MAX_PAGE_ITEMS) + 1
      if @page_number <= 0
        @page_number = 1
      elsif @page_number > last_page
        @page_number = last_page
      end
    rescue StandardError
      logger.error 'Page number not valid!'
    end
    @articles = Rails.cache.fetch("articles/index/#{@page_number}", expires_in: 1.week) do
      Article.where(status: 1)
             .without(:article_helper_method, :article_type, :date_filter, :email, :partial_1)
             .desc(:published_date)
             .skip((@page_number - 1) * Ufo::MAX_PAGE_ITEMS)
             .limit(Ufo::MAX_PAGE_ITEMS)
             .entries
    end
    @page_title = 'Articles'
    @page_description = 'Read the latest UFO research articles, analysis, ' \
                        'and investigations from the UFO Hunters community worldwide'

    respond_to do |format|
      format.html # index.html.erb
      format.json { render json: @articles }
    end
  end

  # GET /articles/1
  # GET /articles/1.json
  def show
    @menu = 'articles'
    @article = Rails.cache.fetch("articles/#{params[:id]}", expires_in: 1.month) do
      Article.without(:email).find(params.expect(:id))
    end
    # The article doc above is cached for a month, so re-read the related ids under a short-lived key
    # (set by hand via mongosh) instead of trusting the cached copy.
    @related_articles = Rails.cache.fetch("articles/#{@article.id}/related", expires_in: 1.hour) do
      Article.only(:related_article_ids).find(@article.id).published_related_articles
    end
    @page_title = ArticlesHelper.friendly_title(@article)
    @page_description = "#{@article.teaser[0..200]}..."

    if @article.article_helper_method.present? && ArticlesHelper.respond_to?(@article.article_helper_method.to_sym)
      @ufo_list = ArticlesHelper.send @article.article_helper_method.to_sym, @article
    end

    respond_to do |format|
      format.html # show.html.erb
      format.json { render json: @article }
    end
  end

  # GET /articles/new
  def new
    @article = Article.new

    respond_to do |format|
      format.html # new.html.erb
    end
  end

  # GET /articles/1/edit
  # @article is loaded and ownership-checked by the set_owned_article before_action.
  def edit; end

  # POST /articles
  # POST /articles.json
  def create
    @article = current_user.articles.new(article_params)

    respond_to do |format|
      if @article.save
        format.html { redirect_to action: 'myspace', notice: 'Article was successfully created.' }
        format.json { render json: @article, status: :created, location: @article }
      else
        format.html { render action: 'new' }
        format.json { render json: @article.errors, status: :unprocessable_content }
      end
    end
  end

  # PUT /articles/1
  # PUT /articles/1.json
  def update
    respond_to do |format|
      if @article.update(article_params)
        format.html { redirect_to action: 'myspace', notice: 'Article was successfully updated.' }
        format.json { head :no_content }
      else
        format.html { render action: 'edit' }
        format.json { render json: @article.errors, status: :unprocessable_content }
      end
    end
  end

  # DELETE /articles/1
  # DELETE /articles/1.json
  def destroy
    @article.destroy

    respond_to do |format|
      format.html { redirect_to action: 'myspace' }
      format.json { head :no_content }
    end
  end

  # GET /articles/myspace
  def myspace
    @menu = 'myspace'
    @articles = Article.where(user: session[:user_id]).includes(:user).desc(:published_date)

    @page_title = 'Articles'
    @page_description = 'Manage and view your published UFO research articles on UFO Hunters'

    respond_to do |format|
      format.html # index.html.erb
    end
  end

  # GET /articles/myspace
  def uforesearchteam
    @menu = 'uforesearchteam'
    @user = User.new

    @page_title = 'UFO Research Team - Articles'
    @page_description = 'Join the UFO Hunters research team — contribute articles, ' \
                        'investigate sightings, and collaborate with UFO researchers worldwide'

    respond_to do |format|
      format.html # index.html.erb
    end
  end

  def num_articles
    Rails.cache.fetch('articles/num_articles', expires_in: 1.day) do
      Article.where(status: 1).count
    end
  end

  private

  # Loads the article scoped to the current user so a logged-in user can only
  # edit/update/destroy their own articles (prevents IDOR). A non-owner (or
  # missing id) is redirected instead of touching another author's content.
  def set_owned_article
    # where(...).first (not find): mongoid.yml sets raise_not_found_error: false,
    # so find would return nil rather than raise. A nil result means the article
    # does not exist OR belongs to another user -- both must be refused.
    @article = current_user.articles.where(_id: params[:id]).first
    return if @article

    redirect_to articles_myspace_path, alert: 'Article not found or you do not have permission to modify it.'
  end

  def set_public_cache
    expires_in 1.day, public: true
  end

  # user_id is intentionally NOT permitted: the owner is bound server-side via
  # current_user.articles.new, so authorship cannot be forged via mass assignment.
  def article_params
    params.expect(article: %i[title status teaser body published_date])
  end
end
