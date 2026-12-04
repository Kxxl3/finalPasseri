FROM ruby:3.2.2

# ffmpeg: para leer la onda real y la duración de las canciones
RUN apt-get update && apt-get install -y nodejs npm ffmpeg
RUN npm install -g yarn

RUN mkdir /app_passeri
WORKDIR /app_passeri

# Copiar el Gemfile y el Gemfile.lock al contenedor
COPY Gemfile Gemfile.lock ./

# Instala las dependencias de la aplicación
RUN bundle install 

# Agrega la ruta de ejecutables de bundler al PATH
ENV PATH="/app_passeri/bin:${PATH}"

# Expone el puerto en el que tu aplicación escucha
EXPOSE 3000

# Define el comando para iniciar tu aplicación
CMD ["bundle", "exec", "rails", "server", "-p", "3000", "-b", "0.0.0.0"]
